#pragma once

#include <MpvQt/mpvabstractitem.h>
#include <QColor>
#include <QtQml/qqmlregistration.h>
#include <atomic>
#include <memory>

// One mpv instance. QML drives it with command()/setProperty() and hears back
// through mpvChanged(). Properties are observed by name from QML (observe()).
class MpvItem : public MpvAbstractItem
{
    Q_OBJECT
    QML_ELEMENT

public:
    explicit MpvItem(QQuickItem *parent = nullptr);
    ~MpvItem() override;

    Q_INVOKABLE void observe(const QString &name, const QString &type);
    // Grabs the current frame off the GUI thread and reports its most vivid
    // colour through accentSampled(); never blocks playback or the overlay.
    Q_INVOKABLE void sampleAccent();

Q_SIGNALS:
    void mpvChanged(const QString &name, const QVariant &value);
    void fileLoaded();
    void endFile(const QString &reason);
    void accentSampled(const QColor &colour);

private:
    std::shared_ptr<std::atomic_bool> m_alive;
    std::atomic_bool m_sampling{false};
};
