#pragma once

#include <QQuickItem>
#include <QtQml/qqmlregistration.h>

// What really draws this window, asked of the window's own graphics while it's open:
// api is "OpenGL", "Vulkan", "Software" ..., renderer the driver's own name for itself
// ("Mesa Intel(R) HD Graphics 4000 (IVB GT2)", or "llvmpipe ..." when it's the processor).
class DrawnBy : public QQuickItem
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString api MEMBER m_api NOTIFY known)
    Q_PROPERTY(QString renderer MEMBER m_renderer NOTIFY known)

public:
    explicit DrawnBy(QQuickItem *parent = nullptr);

Q_SIGNALS:
    void known();

private:
    void ask(QQuickWindow *window);

    QString m_api;
    QString m_renderer;
};
