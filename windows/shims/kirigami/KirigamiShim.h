// The two attached types of Kirigami that the shared QML uses: Kirigami.FormData (labels in the
// settings form) and Kirigami.Theme (colour set and the small font).
#pragma once
#include <QColor>
#include <QFont>
#include <QObject>
#include <QtQml/qqml.h>

class FormDataAttached : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString label READ label WRITE setLabel NOTIFY labelChanged)
    Q_PROPERTY(bool isSection READ isSection WRITE setIsSection NOTIFY isSectionChanged)
public:
    using QObject::QObject;
    QString label() const { return m_label; }
    void setLabel(const QString &v) { if (v != m_label) { m_label = v; emit labelChanged(); } }
    bool isSection() const { return m_isSection; }
    void setIsSection(bool v) { if (v != m_isSection) { m_isSection = v; emit isSectionChanged(); } }
signals:
    void labelChanged();
    void isSectionChanged();
private:
    QString m_label;
    bool m_isSection = false;
};

class FormData : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("Attached only")
    QML_ATTACHED(FormDataAttached)
public:
    static FormDataAttached *qmlAttachedProperties(QObject *object) { return new FormDataAttached(object); }
};

// Lets FormLayout.qml read a child's FormData (QML can't name its own module's attached type).
class FormDataReader : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    Q_INVOKABLE QObject *of(QObject *item) const { return qmlAttachedPropertiesObject<FormData>(item, false); }
};

class ThemeAttached : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int colorSet READ colorSet WRITE setColorSet NOTIFY changed)
    Q_PROPERTY(bool inherit READ inherit WRITE setInherit NOTIFY changed)
    Q_PROPERTY(QFont defaultFont READ defaultFont CONSTANT)
    Q_PROPERTY(QFont smallFont READ smallFont CONSTANT)
    Q_PROPERTY(QColor textColor READ textColor CONSTANT)
    Q_PROPERTY(QColor disabledTextColor READ disabledTextColor CONSTANT)
    Q_PROPERTY(QColor backgroundColor READ backgroundColor CONSTANT)
    Q_PROPERTY(QColor highlightColor READ highlightColor CONSTANT)
public:
    using QObject::QObject;
    int colorSet() const { return m_colorSet; }
    void setColorSet(int v) { m_colorSet = v; emit changed(); }
    bool inherit() const { return m_inherit; }
    void setInherit(bool v) { m_inherit = v; emit changed(); }
    QFont defaultFont() const;
    QFont smallFont() const;
    QColor textColor() const { return QColor(0xff, 0xff, 0xff); }
    QColor disabledTextColor() const { return QColor(0xa1, 0xa1, 0xa6); }
    QColor backgroundColor() const { return QColor(0x1c, 0x1c, 0x1e); }
    QColor highlightColor() const { return QColor(0x0a, 0x84, 0xff); }
signals:
    void changed();
private:
    int m_colorSet = 0;
    bool m_inherit = true;
};

class Theme : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("Attached only")
    QML_ATTACHED(ThemeAttached)
public:
    enum ColorSet { View, Window, Button, Selection, Tooltip, Complementary, Header };
    Q_ENUM(ColorSet)
    static ThemeAttached *qmlAttachedProperties(QObject *object) { return new ThemeAttached(object); }
};
