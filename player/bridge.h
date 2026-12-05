#pragma once

#include <QFile>
#include <QObject>
#include <QProcess>
#include <QSocketNotifier>
#include <unistd.h>
#include <QtQml/qqmlregistration.h>
#include <cstdio>

// Lines to TV mode: one JSON object per line on stdout (positions, finished
// items). TV mode keeps the watch history; the player never writes files.
class Out : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    using QObject::QObject;

    Q_INVOKABLE void write(const QString &line)
    {
        const QByteArray b = line.toUtf8() + '\n';
        fwrite(b.constData(), 1, b.size(), stdout);
        fflush(stdout);
    }
};

// Runs a helper and hands its stdout to QML a line at a time (the controller
// reader, helpers/gamepad.py, shared with TV mode).
class LineProcess : public QObject
{
    Q_OBJECT
    QML_ELEMENT

public:
    explicit LineProcess(QObject *parent = nullptr)
        : QObject(parent)
    {
        connect(&m_proc, &QProcess::readyReadStandardOutput, this, [this]() {
            while (m_proc.canReadLine())
                Q_EMIT line(QString::fromUtf8(m_proc.readLine()).trimmed());
        });
    }
    ~LineProcess() override
    {
        if (m_proc.state() != QProcess::NotRunning) {
            m_proc.terminate();
            if (!m_proc.waitForFinished(800))
                m_proc.kill();
        }
    }

    Q_INVOKABLE void start(const QString &program, const QStringList &args)
    {
        m_proc.setProcessChannelMode(QProcess::ForwardedErrorChannel);
        m_proc.start(program, args);
    }

Q_SIGNALS:
    void line(const QString &text);

private:
    QProcess m_proc;
};

// Commands from TV mode on stdin, one per line: "act <action>" or "quit".
// Lets TV mode (and tests) drive the player without faking key presses.
class Stdin : public QObject
{
    Q_OBJECT
    QML_ELEMENT

public:
    explicit Stdin(QObject *parent = nullptr)
        : QObject(parent)
        , m_notifier(STDIN_FILENO, QSocketNotifier::Read)
    {
        connect(&m_notifier, &QSocketNotifier::activated, this, [this]() {
            char buf[4096];
            const ssize_t n = ::read(STDIN_FILENO, buf, sizeof buf);
            if (n <= 0) {
                m_notifier.setEnabled(false);
                return;
            }
            m_buf.append(buf, n);
            int i;
            while ((i = m_buf.indexOf('\n')) >= 0) {
                const QString l = QString::fromUtf8(m_buf.left(i)).trimmed();
                m_buf.remove(0, i + 1);
                if (!l.isEmpty())
                    Q_EMIT line(l);
            }
        });
    }

Q_SIGNALS:
    void line(const QString &text);

private:
    QSocketNotifier m_notifier;
    QByteArray m_buf;
};
