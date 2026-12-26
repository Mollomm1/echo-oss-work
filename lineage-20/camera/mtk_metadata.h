// The part of MediaTek's metadata interface (libcam.metadata.so, Android 7) used by sensors.cpp,
// written from the names the library exports.
#pragma once
#include <stdint.h>
namespace NSCam {
template <typename T> struct Type2Type { typedef T OriginalType; };
struct MPoint { int x, y; };
struct MSize { int w, h; };
struct MRect { MPoint p; MSize s; };
struct MRational { int num, den; };
class IMetadata {
public:
    typedef uint32_t Tag_t;
    struct Memory;
    class IEntry {
    public:
        class Implementor;
        virtual ~IEntry();
        explicit IEntry(Tag_t tag);
        IEntry(IEntry const& other);
        Tag_t tag() const;
        bool isEmpty() const;
        unsigned count() const;
#define ITEM(T) void push_back(T const& item, Type2Type<T>); T const& itemAt(unsigned index, Type2Type<T>) const;
        ITEM(uint8_t) ITEM(int32_t) ITEM(float) ITEM(int64_t) ITEM(double)
        ITEM(MPoint) ITEM(MSize) ITEM(MRect) ITEM(MRational) ITEM(IMetadata)
#undef ITEM
    protected:
        Implementor* mpImp;
    };
    class Implementor;
    virtual ~IMetadata();
    IMetadata();
    IMetadata(IMetadata const& other);
    unsigned count() const;
    IEntry const& entryAt(unsigned index) const;
    IEntry entryFor(Tag_t tag) const;
    int update(Tag_t tag, IEntry const& entry);
protected:
    Implementor* mpImp;
};
}
