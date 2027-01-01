#include "keyedlist.h"

#include <QSet>

using namespace Qt::StringLiterals;

KeyedList::KeyedList(QObject *parent)
    : QAbstractListModel(parent)
{
}

QString KeyedList::keyOf(const QVariant &row) const
{
    return row.toMap().value(m_key).toString();
}

int KeyedList::find(const QString &key) const
{
    for (int i = 0; i < m_rows.size(); ++i) {
        if (keyOf(m_rows[i]) == key) {
            return i;
        }
    }
    return -1;
}

QVariantList KeyedList::sorted(const QVariantList &rows) const
{
    if (m_rank.isEmpty()) {
        return rows;
    }
    struct Row {
        QVariant all;
        qreal rank;
        bool first;
    };
    QHash<QString, int> places;
    for (int i = 0; i < m_rows.size(); ++i) {
        places.insert(keyOf(m_rows[i]), i);
    }
    // As they were before, with whoever is new at the end.
    QList<Row> before(m_rows.size());
    QList<Row> fresh;
    for (const auto &one : rows) {
        const auto map = one.toMap();
        const auto value = map.value(m_rank);
        const Row row{one, value.isNull() ? -1e9 : value.toDouble(), !m_first.isEmpty() && map.value(m_first).toBool()};
        const auto place = places.constFind(map.value(m_key).toString());
        place == places.cend() ? fresh.append(row) : void(before[*place] = row);
    }
    before.removeIf([](const Row &row) { return !row.all.isValid(); });
    const auto known = before.size();
    before += fresh;
    for (qsizetype i = 1; i < before.size(); ++i) {
        const qreal slack = i < known ? m_slack : 0;
        for (auto at = i; at > 0; --at) {
            const auto &above = before[at - 1], &below = before[at];
            if (below.first == above.first ? below.rank <= above.rank + slack : above.first) {
                break;
            }
            before.swapItemsAt(at - 1, at);
        }
    }
    QVariantList list;
    for (const auto &row : std::as_const(before)) {
        list << row.all;
    }
    return list;
}

void KeyedList::setRows(const QVariantList &rows)
{
    const auto wanted = sorted(rows);
    if (wanted == m_rows) {
        return;
    }
    QSet<QString> keys;
    for (const auto &row : wanted) {
        keys.insert(keyOf(row));
    }
    for (int i = count() - 1; i >= 0; --i) {
        if (!keys.contains(keyOf(m_rows[i]))) {
            beginRemoveRows({}, i, i);
            m_rows.removeAt(i);
            endRemoveRows();
        }
    }
    for (int i = 0; i < wanted.size(); ++i) {
        const auto key = keyOf(wanted[i]);
        int at = i;
        while (at < m_rows.size() && keyOf(m_rows[at]) != key) {
            ++at;
        }
        if (at >= m_rows.size()) {
            beginInsertRows({}, i, i);
            m_rows.insert(i, wanted[i]);
            endInsertRows();
            continue;
        }
        if (at != i) {
            beginMoveRows({}, at, at, {}, i);
            m_rows.move(at, i);
            endMoveRows();
        }
        if (m_rows[i] != wanted[i]) {
            m_rows[i] = wanted[i];
            Q_EMIT dataChanged(index(i), index(i));
        }
    }
    // Two with the same key, only the first of them stays.
    if (m_rows.size() > wanted.size()) {
        beginRemoveRows({}, int(wanted.size()), count() - 1);
        m_rows.resize(wanted.size());
        endRemoveRows();
    }
    Q_EMIT rowsChanged();
}

int KeyedList::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : count();
}

QVariant KeyedList::data(const QModelIndex &index, int role) const
{
    return role == Qt::UserRole && index.isValid() && index.row() < m_rows.size() ? m_rows[index.row()] : QVariant();
}

QHash<int, QByteArray> KeyedList::roleNames() const
{
    return {{Qt::UserRole, "row"}};
}
