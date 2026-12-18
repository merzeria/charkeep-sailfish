// Reads a JSON array of characters on stdin and writes, for each, what the
// Omasheet app's Character::derive and forPlugin make of it.
#include "character.h"
#include <QCoreApplication>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <cstdio>
int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    QFile in;
    if (!in.open(stdin, QIODevice::ReadOnly))
        return 1;
    const QJsonArray list = QJsonDocument::fromJson(in.readAll()).array();
    QJsonArray out;
    for (const QJsonValue &v : list) {
        const QJsonObject d = Character::derive(v.toObject());
        out.append(QJsonObject{{"derive", d}, {"plugin", Character::forPlugin(d)}});
    }
    const QByteArray text = QJsonDocument(out).toJson(QJsonDocument::Compact);
    fwrite(text.constData(), 1, text.size(), stdout);
    return 0;
}
