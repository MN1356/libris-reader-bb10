#ifndef JSONLITE_HPP
#define JSONLITE_HPP

#include <QByteArray>
#include <QString>
#include <QVariant>
#include <QVariantList>
#include <QVariantMap>
#include <cstring>

namespace LibrisJson {

namespace detail {

struct Parser {
    const char *p;
    const char *end;
    int depth;

    void skipWs() {
        while (p < end) {
            unsigned char c = static_cast<unsigned char>(*p);
            if (c == ' ' || c == '\t' || c == '\n' || c == '\r') ++p;
            else break;
        }
    }

    static int hexVal(char c) {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
        if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
        return -1;
    }

    bool parseHex4(quint16 &out) {
        if (p + 4 > end) return false;
        quint16 v = 0;
        for (int i = 0; i < 4; ++i) {
            int d = hexVal(p[i]);
            if (d < 0) return false;
            v = static_cast<quint16>((v << 4) | d);
        }
        p += 4;
        out = v;
        return true;
    }

    bool parseString(QString &out) {
        if (p >= end || *p != '"') return false;
        ++p;
        QByteArray utf8;
        out.clear();
        while (p < end) {
            char ch = *p++;
            if (ch == '"') {
                if (!utf8.isEmpty()) out += QString::fromUtf8(utf8.constData(), utf8.size());
                return true;
            }
            if (ch == '\\') {
                if (p >= end) return false;
                if (!utf8.isEmpty()) {
                    out += QString::fromUtf8(utf8.constData(), utf8.size());
                    utf8.clear();
                }
                char esc = *p++;
                switch (esc) {
                case '"':  out += QLatin1Char('"'); break;
                case '\\': out += QLatin1Char('\\'); break;
                case '/':  out += QLatin1Char('/'); break;
                case 'b':  out += QLatin1Char('\b'); break;
                case 'f':  out += QLatin1Char('\f'); break;
                case 'n':  out += QLatin1Char('\n'); break;
                case 'r':  out += QLatin1Char('\r'); break;
                case 't':  out += QLatin1Char('\t'); break;
                case 'u': {
                    quint16 u1 = 0;
                    if (!parseHex4(u1)) return false;
                    out += QChar(u1);
                    break;
                }
                default: return false;
                }
            } else {
                utf8.append(ch);
            }
        }
        return false;
    }

    bool parseNumber(QVariant &out) {
        const char *start = p;
        if (p < end && *p == '-') ++p;
        if (p >= end) return false;
        if (*p == '0') {
            ++p;
        } else if (*p >= '1' && *p <= '9') {
            while (p < end && *p >= '0' && *p <= '9') ++p;
        } else {
            return false;
        }
        bool isFloat = false;
        if (p < end && *p == '.') {
            isFloat = true;
            ++p;
            if (p >= end || *p < '0' || *p > '9') return false;
            while (p < end && *p >= '0' && *p <= '9') ++p;
        }
        if (p < end && (*p == 'e' || *p == 'E')) {
            isFloat = true;
            ++p;
            if (p < end && (*p == '+' || *p == '-')) ++p;
            if (p >= end || *p < '0' || *p > '9') return false;
            while (p < end && *p >= '0' && *p <= '9') ++p;
        }
        QByteArray numBytes(start, static_cast<int>(p - start));
        bool ok = false;
        if (!isFloat) {
            qlonglong iv = numBytes.toLongLong(&ok);
            if (ok) {
                out = QVariant(iv);
                return true;
            }
        }
        double dv = numBytes.toDouble(&ok);
        if (!ok) return false;
        out = QVariant(dv);
        return true;
    }

    bool parseValue(QVariant &out) {
        skipWs();
        if (p >= end) return false;
        char c = *p;
        if (c == '"') {
            QString s;
            if (!parseString(s)) return false;
            out = s;
            return true;
        }
        if (c == '{') {
            if (depth >= 64) return false;
            ++depth;
            ++p;
            QVariantMap obj;
            skipWs();
            if (p < end && *p == '}') { ++p; --depth; out = obj; return true; }
            while (p < end) {
                skipWs();
                QString key;
                if (!parseString(key)) { --depth; return false; }
                skipWs();
                if (p >= end || *p != ':') { --depth; return false; }
                ++p;
                QVariant val;
                if (!parseValue(val)) { --depth; return false; }
                obj.insert(key, val);
                skipWs();
                if (p < end && *p == ',') { ++p; continue; }
                if (p < end && *p == '}') { ++p; --depth; out = obj; return true; }
                --depth;
                return false;
            }
            --depth;
            return false;
        }
        if (c == '[') {
            if (depth >= 64) return false;
            ++depth;
            ++p;
            QVariantList arr;
            skipWs();
            if (p < end && *p == ']') { ++p; --depth; out = arr; return true; }
            while (p < end) {
                QVariant val;
                if (!parseValue(val)) { --depth; return false; }
                arr.append(val);
                skipWs();
                if (p < end && *p == ',') { ++p; continue; }
                if (p < end && *p == ']') { ++p; --depth; out = arr; return true; }
                --depth;
                return false;
            }
            --depth;
            return false;
        }
        if (c == 't' && p + 4 <= end && memcmp(p, "true", 4) == 0) {
            p += 4; out = QVariant(true); return true;
        }
        if (c == 'f' && p + 5 <= end && memcmp(p, "false", 5) == 0) {
            p += 5; out = QVariant(false); return true;
        }
        if (c == 'n' && p + 4 <= end && memcmp(p, "null", 4) == 0) {
            p += 4; out = QVariant(); return true;
        }
        return parseNumber(out);
    }
};

} // namespace detail

inline QVariant parse(const QByteArray &data, bool *ok = 0)
{
    if (ok) *ok = false;
    detail::Parser parser;
    parser.p = data.constData();
    parser.end = parser.p + data.size();
    parser.depth = 0;

    // Skip UTF-8 BOM if present
    if (data.size() >= 3 &&
        static_cast<unsigned char>(parser.p[0]) == 0xEF &&
        static_cast<unsigned char>(parser.p[1]) == 0xBB &&
        static_cast<unsigned char>(parser.p[2]) == 0xBF) {
        parser.p += 3;
    }

    QVariant result;
    if (!parser.parseValue(result)) {
        return QVariant();
    }
    parser.skipWs();
    if (parser.p != parser.end) {
        return QVariant();
    }
    if (ok) *ok = true;
    return result;
}

} // namespace LibrisJson

#endif // JSONLITE_HPP
