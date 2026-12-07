#include "mpvitem.h"

#include <MpvQt/mpvcontroller.h>
#include <QMetaObject>
#include <QPointer>
#include <QThreadPool>
#include <cmath>
#include <mpv/client.h>

MpvItem::MpvItem(QQuickItem *parent)
    : MpvAbstractItem(parent)
    , m_alive(std::make_shared<std::atomic_bool>(true))
{
    // Hardware decoding where it is safe (NVDEC/VAAPI), software otherwise.
    setProperty(QStringLiteral("hwdec"), QStringLiteral("auto-safe"));
    setProperty(QStringLiteral("vo"), QStringLiteral("libmpv"));
    setProperty(QStringLiteral("keep-open"), QStringLiteral("yes"));
    setProperty(QStringLiteral("idle"), QStringLiteral("yes"));
    setProperty(QStringLiteral("input-default-bindings"), false);
    setProperty(QStringLiteral("osc"), false);
    setProperty(QStringLiteral("ytdl"), true);
    setProperty(QStringLiteral("script-opts"), QStringLiteral("ytdl_hook-ytdl_path=yt-dlp"));
    setProperty(QStringLiteral("ytdl-format"), QStringLiteral("bestvideo[height<=2160]+bestaudio/best"));
    setProperty(QStringLiteral("sub-auto"), QStringLiteral("fuzzy"));
    setProperty(QStringLiteral("slang"), QStringLiteral("en,eng"));
    setProperty(QStringLiteral("cache"), QStringLiteral("yes"));
    setProperty(QStringLiteral("demuxer-max-bytes"), QStringLiteral("256MiB"));
    setProperty(QStringLiteral("audio-client-name"), QStringLiteral("Caelestia TV"));
    // Don't let libmpv hold Qt's render thread until each frame's display time (up to
    // 50 ms a frame by default): that made every animation over a playing video stutter.
    setProperty(QStringLiteral("video-timing-offset"), 0);

    connect(mpvController(), &MpvController::propertyChanged, this, &MpvItem::mpvChanged, Qt::QueuedConnection);
    connect(mpvController(), &MpvController::fileLoaded, this, &MpvItem::fileLoaded, Qt::QueuedConnection);
    connect(mpvController(), &MpvController::endFile, this, &MpvItem::endFile, Qt::QueuedConnection);
}

MpvItem::~MpvItem()
{
    *m_alive = false;
    // A frame grab may still be running against this mpv instance.
    while (m_sampling.load())
        QThreadPool::globalInstance()->waitForDone(50);
}

void MpvItem::observe(const QString &name, const QString &type)
{
    mpv_format f = MPV_FORMAT_STRING;
    if (type == QLatin1String("double"))
        f = MPV_FORMAT_DOUBLE;
    else if (type == QLatin1String("int"))
        f = MPV_FORMAT_INT64;
    else if (type == QLatin1String("bool"))
        f = MPV_FORMAT_FLAG;
    else if (type == QLatin1String("node"))
        f = MPV_FORMAT_NODE;
    observeProperty(name, f);
}

static QColor vivid(const unsigned char *data, int w, int h, int stride)
{
    // Hue histogram weighted by saturation and brightness: the colour a person
    // would call "the colour of this shot", not the muddy average.
    constexpr int bins = 36;
    double weight[bins] = {};
    double rs[bins] = {}, gs[bins] = {}, bs[bins] = {};
    const int step = std::max(1, std::min(w, h) / 90);
    for (int y = 0; y < h; y += step) {
        const unsigned char *row = data + static_cast<size_t>(y) * stride;
        for (int x = 0; x < w; x += step) {
            const unsigned char *p = row + x * 4; // bgr0
            const QColor c(p[2], p[1], p[0]);
            const double s = c.hsvSaturationF(), v = c.valueF();
            if (v < 0.18 || s < 0.22)
                continue;
            const int hue = c.hsvHue();
            if (hue < 0)
                continue;
            const int bin = hue * bins / 360;
            const double wgt = s * s * v;
            weight[bin] += wgt;
            rs[bin] += p[2] * wgt;
            gs[bin] += p[1] * wgt;
            bs[bin] += p[0] * wgt;
        }
    }
    int best = -1;
    double bestW = 0;
    for (int i = 0; i < bins; i++) {
        // Neighbouring bins count a little, so a hue split across two still wins.
        const double wv = weight[i] + 0.5 * (weight[(i + 1) % bins] + weight[(i + bins - 1) % bins]);
        if (wv > bestW) {
            bestW = wv;
            best = i;
        }
    }
    if (best < 0 || weight[best] <= 0)
        return {};
    QColor c(int(rs[best] / weight[best]), int(gs[best] / weight[best]), int(bs[best] / weight[best]));
    // Lift it to a tone that reads on a dark overlay (like an M3 primary).
    float hh, ss, ll;
    c.getHslF(&hh, &ss, &ll);
    return QColor::fromHslF(hh, std::clamp(ss, 0.45f, 0.9f), 0.78f);
}

void MpvItem::sampleAccent()
{
    bool expected = false;
    if (!m_sampling.compare_exchange_strong(expected, true))
        return;
    mpv_handle *mpv = mpvController()->mpv();
    auto alive = m_alive;
    QPointer<MpvItem> self(this);
    QThreadPool::globalInstance()->start([this, mpv, alive, self]() {
        QColor result;
        if (alive->load() && mpv) {
            const char *args[] = {"screenshot-raw", "video", "bgr0", nullptr};
            mpv_node node;
            if (mpv_command_ret(mpv, args, &node) >= 0) {
                if (node.format == MPV_FORMAT_NODE_MAP) {
                    int64_t w = 0, h = 0, stride = 0;
                    const mpv_byte_array *bytes = nullptr;
                    for (int i = 0; i < node.u.list->num; i++) {
                        const char *k = node.u.list->keys[i];
                        const mpv_node &v = node.u.list->values[i];
                        if (!strcmp(k, "w"))
                            w = v.u.int64;
                        else if (!strcmp(k, "h"))
                            h = v.u.int64;
                        else if (!strcmp(k, "stride"))
                            stride = v.u.int64;
                        else if (!strcmp(k, "data") && v.format == MPV_FORMAT_BYTE_ARRAY)
                            bytes = v.u.ba;
                    }
                    if (bytes && w > 0 && h > 0 && stride > 0)
                        result = vivid(static_cast<const unsigned char *>(bytes->data), int(w), int(h), int(stride));
                }
                mpv_free_node_contents(&node);
            }
        }
        m_sampling = false;
        if (result.isValid() && alive->load())
            QMetaObject::invokeMethod(self, [self, result]() {
                if (self)
                    Q_EMIT self->accentSampled(result);
            }, Qt::QueuedConnection);
    });
}
