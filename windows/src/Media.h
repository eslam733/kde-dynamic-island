// Music from Windows' media sessions (GlobalSystemMediaTransportControlsSessionManager): every
// app that shows in the Windows volume flyout's media controls (Spotify, browsers, Media Player).
// The properties and functions match what the shared Logic.qml reads from `src`.
#pragma once
#include "MediaState.h"
#include <QObject>
#include <QVariant>
#include <QVariantList>
#include <QtQml/qqml.h>
#include <memory>

class Media : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool hasPlayer READ hasPlayer NOTIFY changed)
    Q_PROPERTY(bool isPlaying READ isPlaying NOTIFY changed)
    Q_PROPERTY(QString trackTitle READ trackTitle NOTIFY changed)
    Q_PROPERTY(QString trackArtist READ trackArtist NOTIFY changed)
    Q_PROPERTY(QString artUrl READ artUrl NOTIFY artChanged)
    Q_PROPERTY(double trackLength READ trackLength NOTIFY changed)
    Q_PROPERTY(QString playerIcon READ playerIcon NOTIFY changed)
    Q_PROPERTY(QString playerName READ playerName NOTIFY changed)
    Q_PROPERTY(bool canSeek READ canSeek NOTIFY changed)
    Q_PROPERTY(double rate READ rate NOTIFY changed)
    Q_PROPERTY(double positionBase READ positionBase NOTIFY positionChanged)
    Q_PROPERTY(double positionStamp READ positionStamp NOTIFY positionChanged)
    Q_PROPERTY(QVariantList players READ players NOTIFY playersChanged)
    Q_PROPERTY(QString currentPlayerId READ currentPlayerId NOTIFY playersChanged)
    Q_PROPERTY(QVariant shuffle READ shuffle NOTIFY changed)
    Q_PROPERTY(QVariant loopStatus READ loopStatus NOTIFY changed)
public:
    explicit Media(QObject *parent = nullptr);
    ~Media() override;

    bool hasPlayer() const { return isPlayer(m_now); }
    bool isPlaying() const { return m_now.status == MediaPlaying; }
    QString trackTitle() const { return m_now.title; }
    QString trackArtist() const { return m_now.artist; }
    QString artUrl() const { return m_artUrl; }
    double trackLength() const { return m_now.lengthUs; }
    QString playerIcon() const { return QStringLiteral("media-playback-start"); }
    QString playerName() const { return m_now.appName; }
    bool canSeek() const { return m_canSeek; }
    double rate() const { return m_rate; }
    double positionBase() const { return m_now.positionUs; }
    double positionStamp() const { return m_positionStamp; }
    QVariantList players() const { return m_players; }
    QString currentPlayerId() const { return m_now.id; }
    QVariant shuffle() const { return m_shuffle; }
    QVariant loopStatus() const { return m_loop; }

    Q_INVOKABLE void requestPosition();
    Q_INVOKABLE void playPause();
    Q_INVOKABLE void previousTrack();
    Q_INVOKABLE void nextTrack();
    Q_INVOKABLE void raisePlayer();
    Q_INVOKABLE void seekTo(double microseconds);
    Q_INVOKABLE void selectPlayer(const QString &id);
    Q_INVOKABLE void toggleShuffle();
    Q_INVOKABLE void cycleLoop();
    // Self-test hook: shows a made-up song (no media session needed).
    Q_INVOKABLE void fake(const QString &title, const QString &artist, bool playing);

    // Filled in on the GUI thread from WinRT's threads.
    struct Reading {
        MediaSnapshot snapshot;
        bool canSeek = false;
        double rate = 1;
        double positionStamp = 0;
        QVariant shuffle;
        QVariant loop;
        QVariantList players;
        QString artFile;     // empty: keep the current picture
        bool artGone = false;
    };
    void apply(const Reading &reading);

signals:
    void changed();
    void artChanged();
    void positionChanged();
    void playersChanged();

public:
    struct Impl;

private:
    std::unique_ptr<Impl> d;
    MediaSnapshot m_now;
    QString m_artUrl;
    bool m_canSeek = false;
    double m_rate = 1;
    double m_positionStamp = 0;
    QVariant m_shuffle;
    QVariant m_loop;
    QVariantList m_players;
    bool m_faked = false;
};
