#include "MediaState.h"

bool isPlayer(const MediaSnapshot &s)
{
    if (s.title.trimmed().isEmpty()) {
        return false;
    }
    if (s.status != MediaPlaying && s.status != MediaPaused) {
        return false;
    }
    const bool finishedClip = s.status == MediaPaused && s.lengthUs > 0
        && s.positionUs >= s.lengthUs - 1.5e6;
    return !finishedClip;
}
