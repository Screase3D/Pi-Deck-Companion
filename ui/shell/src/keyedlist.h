// A list that is told anew again and again, such as everything in reach. Rows
// keep their place on the screen and glide when they change it, so whoever
// wants to touch one does not hit another.
#pragma once

#include <QAbstractListModel>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

class KeyedList : public QAbstractListModel
{
    Q_OBJECT
    QML_ELEMENT
    /// Maps, each with an own text under `key`.
    Q_PROPERTY(QVariantList rows READ rows WRITE setRows NOTIFY rowsChanged)
    Q_PROPERTY(QString key MEMBER m_key)
    /// Name of a number, the largest comes first. Without it the order of
    /// `rows` counts.
    Q_PROPERTY(QString rank MEMBER m_rank)
    /// A row has to be that much ahead of its neighbour to overtake it.
    Q_PROPERTY(qreal slack MEMBER m_slack)
    /// Those where this is true stay on top.
    Q_PROPERTY(QString first MEMBER m_first)
    Q_PROPERTY(int count READ count NOTIFY rowsChanged)

public:
    explicit KeyedList(QObject *parent = nullptr);
    QVariantList rows() const { return m_rows; }
    void setRows(const QVariantList &rows);
    int count() const { return int(m_rows.size()); }
    /// Where the row with this key is, -1 for nowhere.
    Q_INVOKABLE int find(const QString &key) const;

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

Q_SIGNALS:
    void rowsChanged();

private:
    QString keyOf(const QVariant &row) const;
    QVariantList sorted(const QVariantList &rows) const;

    QVariantList m_rows;
    QString m_key = QStringLiteral("id");
    QString m_rank;
    QString m_first;
    qreal m_slack = 0;
};
