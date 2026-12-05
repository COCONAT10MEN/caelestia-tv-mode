// Caelestia TV Mode video player.
//
//   caelestia-tv-player --screen NAME --playlist FILE [--gamepad HELPER]
//
// FILE is JSON: { "items": [{ "id", "title", "subtitle", "source", "start",
// "thumb" }], "index": 0, "autoplayNext": true, "accent": "#ffb68f" }.
// It plays full screen on NAME and reports on stdout (see bridge.h).

#include <QCommandLineParser>
#include <QFile>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QScreen>
#include <clocale>

int main(int argc, char *argv[])
{
    QGuiApplication::setDesktopFileName(QStringLiteral("caelestia-tv-player"));
    QGuiApplication app(argc, argv);
    QGuiApplication::setApplicationName(QStringLiteral("Caelestia TV"));
    // libmpv needs the C numeric locale.
    std::setlocale(LC_NUMERIC, "C");

    QCommandLineParser p;
    p.addOption({QStringLiteral("screen"), QStringLiteral("Output to play on"), QStringLiteral("name")});
    p.addOption({QStringLiteral("playlist"), QStringLiteral("Playlist JSON"), QStringLiteral("file")});
    p.addOption({QStringLiteral("gamepad"), QStringLiteral("Controller helper"), QStringLiteral("file")});
    p.process(app);

    QVariantMap playlist;
    QFile f(p.value(QStringLiteral("playlist")));
    if (f.open(QIODevice::ReadOnly))
        playlist = QJsonDocument::fromJson(f.readAll()).toVariant().toMap();
    if (playlist.value(QStringLiteral("items")).toList().isEmpty()) {
        fprintf(stderr, "caelestia-tv-player: nothing to play\n");
        return 2;
    }

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("playlist"), playlist);
    engine.rootContext()->setContextProperty(QStringLiteral("gamepadHelper"), p.value(QStringLiteral("gamepad")));
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, []() { QCoreApplication::exit(3); }, Qt::QueuedConnection);
    engine.loadFromModule("TvPlayer", "Main");
    if (engine.rootObjects().isEmpty())
        return 3;

    auto *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    const QString wanted = p.value(QStringLiteral("screen"));
    for (QScreen *s : QGuiApplication::screens())
        if (s->name() == wanted) {
            win->setScreen(s);
            win->setGeometry(s->geometry());
        }
    win->showFullScreen();
    return app.exec();
}
