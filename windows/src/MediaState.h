// Which Windows media session counts as "a player" for the island (pure, unit-tested).
#pragma once
#include <QString>

struct MediaSnapshot {
    QString id;        // SourceAppUserModelId
    QString appName;
    QString title;
    QString artist;
    int status = 0;    // GlobalSystemMediaTransportControlsSessionPlaybackStatus: 0 closed, 1 opened,
                       // 2 changing, 3 stopped, 4 playing, 5 paused
    double lengthUs = 0;
    double positionUs = 0;
};

enum MediaStatus { MediaClosed = 0, MediaOpened = 1, MediaChanging = 2, MediaStopped = 3,
                   MediaPlaying = 4, MediaPaused = 5 };

// Something is loaded and playing or paused, and it is not a short clip that played to its end
// (browsers keep those as "paused" at the end).
bool isPlayer(const MediaSnapshot &s);
