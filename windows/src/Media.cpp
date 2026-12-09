#include <winrt/Windows.ApplicationModel.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.Control.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>

#include "Media.h"
#include "WinUtil.h"
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <chrono>
#include <mutex>
#include <thread>

using namespace winrt;
using namespace winrt::Windows::Media;
using namespace winrt::Windows::Media::Control;
using namespace winrt::Windows::Storage::Streams;
using Session = GlobalSystemMediaTransportControlsSession;
using Manager = GlobalSystemMediaTransportControlsSessionManager;

namespace {

QString qs(const hstring &s)
{
    return QString::fromWCharArray(s.c_str(), int(s.size()));
}

double toEpochMs(const winrt::Windows::Foundation::DateTime &time)
{
    const auto sys = winrt::clock::to_sys(time);
    return double(std::chrono::duration_cast<std::chrono::milliseconds>(sys.time_since_epoch()).count());
}

double toMicroseconds(const winrt::Windows::Foundation::TimeSpan &span)
{
    return double(std::chrono::duration_cast<std::chrono::microseconds>(span).count());
}

// A readable name for an app id: "Spotify.exe" -> "Spotify", packaged apps by their display name.
QString appName(const hstring &id)
{
    try {
        auto info = winrt::Windows::ApplicationModel::AppInfo::GetFromAppUserModelId(id);
        if (info) {
            return qs(info.DisplayInfo().DisplayName());
        }
    } catch (...) {
    }
    static const QHash<QString, QString> known = {
        {QStringLiteral("msedge"), QStringLiteral("Microsoft Edge")},
        {QStringLiteral("chrome"), QStringLiteral("Google Chrome")},
        {QStringLiteral("firefox"), QStringLiteral("Firefox")},
        {QStringLiteral("spotify"), QStringLiteral("Spotify")},
        {QStringLiteral("vlc"), QStringLiteral("VLC")},
    };
    QString name = qs(id);
    name = name.section(QLatin1Char('!'), 0, 0).section(QLatin1Char('\\'), -1);
    if (name.endsWith(QLatin1String(".exe"), Qt::CaseInsensitive)) {
        name.chop(4);
    }
    return known.value(name.toLower(), name);
}

} // namespace

struct Media::Impl {
    QPointer<Media> owner;
    std::mutex lock;
    Manager manager{nullptr};
    Session session{nullptr};          // the one the island follows
    QString chosenId;                  // empty: follow Windows' current session
    QString artKey;                    // title|artist of the picture we have
    std::thread worker;

    std::vector<winrt::event_token> tokens;
    winrt::event_token sessionsToken{};
    winrt::event_token currentToken{};

    Session pick()
    {
        if (!manager) {
            return nullptr;
        }
        if (!chosenId.isEmpty()) {
            for (const Session &s : manager.GetSessions()) {
                if (qs(s.SourceAppUserModelId()) == chosenId) {
                    return s;
                }
            }
        }
        return manager.GetCurrentSession();
    }

    void unhook()
    {
        if (session) {
            try {
                session.MediaPropertiesChanged(tokens.at(0));
                session.PlaybackInfoChanged(tokens.at(1));
                session.TimelinePropertiesChanged(tokens.at(2));
            } catch (...) {
            }
        }
        tokens.clear();
        session = nullptr;
    }

    void hook(const Session &s)
    {
        session = s;
        if (!s) {
            return;
        }
        tokens.push_back(s.MediaPropertiesChanged([this](auto &&, auto &&) { refresh(true); }));
        tokens.push_back(s.PlaybackInfoChanged([this](auto &&, auto &&) { refresh(false); }));
        tokens.push_back(s.TimelinePropertiesChanged([this](auto &&, auto &&) { refresh(false); }));
    }

    // Re-picks the session and reads everything. Runs on WinRT threads (MTA), never the GUI thread.
    void refresh(bool withArt)
    {
        std::lock_guard guard(lock);
        Reading r;
        try {
            const Session current = pick();
            if (current != session) {
                unhook();
                hook(current);
                withArt = true;
            }
            if (manager) {
                for (const Session &s : manager.GetSessions()) {
                    QVariantMap entry;
                    entry.insert(QStringLiteral("id"), qs(s.SourceAppUserModelId()));
                    entry.insert(QStringLiteral("name"), appName(s.SourceAppUserModelId()));
                    r.players.append(entry);
                }
            }
            if (session) {
                const auto props = session.TryGetMediaPropertiesAsync().get();
                const auto playback = session.GetPlaybackInfo();
                const auto timeline = session.GetTimelineProperties();
                r.snapshot.id = qs(session.SourceAppUserModelId());
                r.snapshot.appName = appName(session.SourceAppUserModelId());
                r.snapshot.title = props ? qs(props.Title()) : QString();
                r.snapshot.artist = props ? qs(props.Artist()) : QString();
                if (props && r.snapshot.artist.isEmpty()) {
                    r.snapshot.artist = qs(props.AlbumArtist());
                }
                r.snapshot.status = int(playback.PlaybackStatus());
                r.snapshot.lengthUs = toMicroseconds(timeline.EndTime() - timeline.StartTime());
                r.snapshot.positionUs = toMicroseconds(timeline.Position() - timeline.StartTime());
                r.positionStamp = toEpochMs(timeline.LastUpdatedTime());
                r.canSeek = playback.Controls().IsPlaybackPositionEnabled() && r.snapshot.lengthUs > 0;
                if (auto rate = playback.PlaybackRate()) {
                    r.rate = rate.Value();
                }
                if (auto shuffle = playback.IsShuffleActive()) {
                    r.shuffle = shuffle.Value();
                }
                if (auto repeat = playback.AutoRepeatMode()) {
                    r.loop = repeat.Value() == MediaPlaybackAutoRepeatMode::Track ? QStringLiteral("Track")
                        : repeat.Value() == MediaPlaybackAutoRepeatMode::List ? QStringLiteral("Playlist")
                        : QStringLiteral("None");
                }
                const QString key = r.snapshot.title + QLatin1Char('|') + r.snapshot.artist;
                if ((withArt || key != artKey) && props) {
                    artKey = key;
                    r.artFile = saveArt(props.Thumbnail(), key);
                    r.artGone = r.artFile.isEmpty();
                }
            } else {
                r.artGone = true;
                artKey.clear();
            }
        } catch (...) {
            // A session can vanish while we read it; the next event brings a fresh reading.
            return;
        }
        if (owner) {
            onGuiThread(owner.data(), [o = owner, r]() {
                if (o && !o->m_faked) {   // the self-test's made-up song stays put
                    o->apply(r);
                }
            });
        }
    }

    // Writes the album art to a temporary PNG (QML's Image reads files), named after the song.
    QString saveArt(const IRandomAccessStreamReference &ref, const QString &key)
    {
        if (!ref) {
            return QString();
        }
        try {
            const IRandomAccessStreamWithContentType stream = ref.OpenReadAsync().get();
            const uint32_t size = uint32_t(stream.Size());
            if (!size || size > 20 * 1024 * 1024) {
                return QString();
            }
            Buffer buffer(size);
            const IBuffer filled = stream.ReadAsync(buffer, size, InputStreamOptions::None).get();
            const QByteArray bytes(reinterpret_cast<const char *>(filled.data()), int(filled.Length()));
            const QString dir = QStandardPaths::writableLocation(QStandardPaths::TempLocation)
                + QStringLiteral("/DynamicIsland");
            QDir().mkpath(dir);
            const QString hash = QString::fromLatin1(QCryptographicHash::hash(key.toUtf8() + bytes.left(4096),
                                                                              QCryptographicHash::Md5).toHex());
            const QString suffix = bytes.startsWith("\x89PNG") ? QStringLiteral(".png")
                : bytes.startsWith("\xff\xd8") ? QStringLiteral(".jpg") : QStringLiteral(".bmp");
            const QString path = dir + QStringLiteral("/art-") + hash + suffix;
            QFile file(path);
            if (!file.exists() && file.open(QIODevice::WriteOnly)) {
                file.write(bytes);
            }
            return path;
        } catch (...) {
            return QString();
        }
    }
};

Media::Media(QObject *parent)
    : QObject(parent)
    , d(std::make_unique<Impl>())
{
    d->owner = this;
    Impl *impl = d.get();
    // RequestAsync().get() may not run on the GUI thread (an STA); start on a worker.
    d->worker = std::thread([impl]() {
        try {
            winrt::init_apartment(winrt::apartment_type::multi_threaded);
            Manager manager = Manager::RequestAsync().get();
            {
                std::lock_guard guard(impl->lock);
                impl->manager = manager;
            }
            impl->sessionsToken = manager.SessionsChanged([impl](auto &&, auto &&) { impl->refresh(false); });
            impl->currentToken = manager.CurrentSessionChanged([impl](auto &&, auto &&) { impl->refresh(true); });
            impl->refresh(true);
        } catch (...) {
        }
    });
}

Media::~Media()
{
    if (d->worker.joinable()) {
        d->worker.join();
    }
    std::lock_guard guard(d->lock);
    d->owner = nullptr;
    d->unhook();
    if (d->manager) {
        try {
            d->manager.SessionsChanged(d->sessionsToken);
            d->manager.CurrentSessionChanged(d->currentToken);
        } catch (...) {
        }
    }
}

void Media::fake(const QString &title, const QString &artist, bool playing)
{
    m_faked = true;
    Reading r;
    r.snapshot.id = QStringLiteral("selftest");
    r.snapshot.appName = QStringLiteral("Self-test");
    r.snapshot.title = title;
    r.snapshot.artist = artist;
    r.snapshot.status = playing ? MediaPlaying : MediaPaused;
    r.snapshot.lengthUs = 200e6;
    r.snapshot.positionUs = 30e6;
    r.canSeek = true;
    r.shuffle = false;
    r.loop = QStringLiteral("None");
    r.players = {QVariantMap{{QStringLiteral("id"), r.snapshot.id}, {QStringLiteral("name"), r.snapshot.appName}}};
    apply(r);
}

void Media::apply(const Reading &r)
{
    const bool positionMoved = r.snapshot.positionUs != m_now.positionUs || r.positionStamp != m_positionStamp;
    const bool playersMoved = r.players != m_players || r.snapshot.id != m_now.id;
    m_now = r.snapshot;
    m_canSeek = r.canSeek;
    m_rate = r.rate;
    m_shuffle = r.shuffle;
    m_loop = r.loop;
    m_players = r.players;
    // Windows stamps the position when the app last reported it; never in the future.
    m_positionStamp = r.positionStamp > 0 ? qMin(r.positionStamp, double(QDateTime::currentMSecsSinceEpoch()))
                                          : double(QDateTime::currentMSecsSinceEpoch());
    if (!r.artFile.isEmpty()) {
        m_artUrl = QUrl::fromLocalFile(r.artFile).toString();
        emit artChanged();
    } else if (r.artGone && !m_artUrl.isEmpty()) {
        m_artUrl.clear();
        emit artChanged();
    }
    emit changed();
    if (positionMoved) {
        emit positionChanged();
    }
    if (playersMoved) {
        emit playersChanged();
    }
}

void Media::requestPosition()
{
    Impl *impl = d.get();
    std::thread([impl]() {
        winrt::init_apartment(winrt::apartment_type::multi_threaded);
        impl->refresh(false);
    }).detach();
}

namespace {
template <typename F>
void withSession(Media::Impl *impl, F &&f)
{
    Session s{nullptr};
    {
        std::lock_guard guard(impl->lock);
        s = impl->session;
    }
    if (!s) {
        return;
    }
    try {
        f(s);   // the Try...Async calls are started here and finish on their own
    } catch (...) {
    }
}
}

void Media::playPause() { withSession(d.get(), [](const Session &s) { s.TryTogglePlayPauseAsync(); }); }
void Media::previousTrack() { withSession(d.get(), [](const Session &s) { s.TrySkipPreviousAsync(); }); }
void Media::nextTrack() { withSession(d.get(), [](const Session &s) { s.TrySkipNextAsync(); }); }

void Media::raisePlayer()
{
    // Windows offers no "bring the player to the front" for media sessions; nothing to do.
}

void Media::seekTo(double microseconds)
{
    const int64_t ticks = int64_t(microseconds * 10);   // TimeSpan counts 100 ns
    withSession(d.get(), [ticks](const Session &s) {
        const auto start = s.GetTimelineProperties().StartTime();
        s.TryChangePlaybackPositionAsync(start.count() + ticks);
    });
}

void Media::selectPlayer(const QString &id)
{
    {
        std::lock_guard guard(d->lock);
        d->chosenId = id;
    }
    requestPosition();
}

void Media::toggleShuffle()
{
    const bool next = !(m_shuffle.isValid() && m_shuffle.toBool());
    withSession(d.get(), [next](const Session &s) { s.TryChangeShuffleActiveAsync(next); });
}

void Media::cycleLoop()
{
    const QString now = m_loop.toString();
    const MediaPlaybackAutoRepeatMode next = now == QLatin1String("None") ? MediaPlaybackAutoRepeatMode::List
        : now == QLatin1String("Playlist") ? MediaPlaybackAutoRepeatMode::Track
                                           : MediaPlaybackAutoRepeatMode::None;
    withSession(d.get(), [next](const Session &s) { s.TryChangeAutoRepeatModeAsync(next); });
}
