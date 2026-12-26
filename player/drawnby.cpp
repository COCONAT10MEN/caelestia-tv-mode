#include "drawnby.h"

#include <QMetaObject>
#include <QOpenGLContext>
#include <QOpenGLFunctions>
#include <QPointer>
#include <QQuickWindow>
#include <QRunnable>
#include <QSGRendererInterface>

static QString apiName(QSGRendererInterface::GraphicsApi api)
{
    switch (api) {
    case QSGRendererInterface::Software:
        return QStringLiteral("Software");
    case QSGRendererInterface::OpenGL:
        return QStringLiteral("OpenGL");
    case QSGRendererInterface::Vulkan:
        return QStringLiteral("Vulkan");
    default:
        return QStringLiteral("Other");
    }
}

DrawnBy::DrawnBy(QQuickItem *parent)
    : QQuickItem(parent)
{
    connect(this, &QQuickItem::windowChanged, this, &DrawnBy::ask);
}

void DrawnBy::ask(QQuickWindow *window)
{
    if (!window)
        return;
    // Runs on the thread that draws, where the graphics can be asked; the answer comes back
    // to this one. Either the item or the window may be gone by then.
    const QPointer<DrawnBy> self(this);
    window->scheduleRenderJob(QRunnable::create([self, window] {
        const auto api = window->rendererInterface()->graphicsApi();
        QString renderer;
        if (api == QSGRendererInterface::OpenGL) {
            if (auto *context = QOpenGLContext::currentContext()) {
                if (const auto *name = context->functions()->glGetString(GL_RENDERER))
                    renderer = QString::fromUtf8(reinterpret_cast<const char *>(name));
            }
        }
        QMetaObject::invokeMethod(window, [self, api, renderer] {
            if (!self)
                return;
            self->m_api = apiName(api);
            self->m_renderer = renderer;
            Q_EMIT self->known();
        }, Qt::QueuedConnection);
    }), QQuickWindow::BeforeRenderingStage);
    window->update();
}
