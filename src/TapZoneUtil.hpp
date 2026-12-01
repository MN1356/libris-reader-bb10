#ifndef TAPZONEUTIL_HPP
#define TAPZONEUTIL_HPP

#include <QString>

namespace LibrisTapZone {

inline QString normalizeTapZoneMode(const QString &mode)
{
    if (mode == "l_bottom" || mode == "r_bottom" || mode == "top_bottom") {
        return mode;
    }
    return QString("sides");
}

inline QString classifyTapZone(double nx, double ny, const QString &mode, bool mangaRtl, bool tapToTurnEnabled)
{
    if (!tapToTurnEnabled) {
        return QString("menu");
    }

    QString norm = normalizeTapZoneMode(mode);
    QString act = QString("menu");

    if (norm == "l_bottom") {
        if (ny > 0.78 && nx >= 0.30 && nx <= 0.70) {
            act = "menu";
        } else if (nx < 0.33) {
            act = "prev";
        } else {
            act = "next";
        }
    } else if (norm == "r_bottom") {
        if (ny > 0.78 && nx >= 0.30 && nx <= 0.70) {
            act = "menu";
        } else if (nx > 0.67) {
            act = "prev";
        } else {
            act = "next";
        }
    } else if (norm == "top_bottom") {
        if (ny < 0.33) {
            act = "prev";
        } else if (ny > 0.67) {
            act = "next";
        } else {
            act = "menu";
        }
    } else {
        if (nx < 0.30) {
            act = "prev";
        } else if (nx > 0.70) {
            act = "next";
        } else {
            act = "menu";
        }
    }

    if (mangaRtl && norm != "top_bottom") {
        if (act == "prev") return QString("next");
        if (act == "next") return QString("prev");
    }
    return act;
}

} // namespace LibrisTapZone

#endif // TAPZONEUTIL_HPP
