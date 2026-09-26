#ifndef TYPING_H
#define TYPING_H

#include <boost/functional/hash.hpp>
#include <unordered_map>
#include <tuple>
#include "llvm/IR/Type.h"
#include "util.hpp"
#include <llvm/IR/Value.h>
#include <llvm/IR/DerivedTypes.h>
#include <llvm/IR/IRBuilder.h>
#include "indirect.h"

enum class BasicType {
    Int8,
    Int16,
    Int32,
    Int64,
    Int128,
    // BigInt
    Float16,
    Float32,
    Float64,
    Float128,
    Boolean,
    Character,
    CString,
    Void,
    Indeterminate // for types the compiler can't infer, e.g. nil
};

struct BabelType;
struct ArrayType {
    xyz::indirect<BabelType> inner;
    llvm::Constant* size;

    bool operator==(const ArrayType& that) const;
};

struct AggregateType {
    std::string name;
    std::deque<std::variant<xyz::indirect<BabelType>, std::tuple<llvm::Constant*, xyz::indirect<BabelType>>>> templateList;

    bool operator==(const AggregateType& that) const = default; // needs to be custom in the future
};

struct PointerType {
    xyz::indirect<BabelType> to;
    bool pointsToConst;

    bool operator==(const PointerType& that) const;
};

struct OptionalType {
    xyz::indirect<BabelType> inner;

    bool operator==(const OptionalType& that) const;
};

struct BabelType {
    std::variant<BasicType, AggregateType, PointerType, OptionalType> type;

    static BabelType Int() { return BabelType{BasicType::Int32}; }
    static BabelType Int8() { return BabelType{BasicType::Int8}; }
    static BabelType Int16() { return BabelType{BasicType::Int16}; }
    static BabelType Int32() { return BabelType{BasicType::Int32}; }
    static BabelType Int64() { return BabelType{BasicType::Int64}; }
    static BabelType Int128() { return BabelType{BasicType::Int128}; }
    static BabelType IntN(unsigned bitWidth);
    static BabelType Float() { return BabelType{BasicType::Float32}; }
    static BabelType Float16() { return BabelType{BasicType::Float16}; }
    static BabelType Float32() { return BabelType{BasicType::Float32}; }
    static BabelType Float64() { return BabelType{BasicType::Float64}; }
    static BabelType Float128() { return BabelType{BasicType::Float128}; }
    static BabelType Double() { return BabelType{BasicType::Float64}; }
    static BabelType Boolean() { return BabelType{BasicType::Boolean}; }
    static BabelType Character() { return BabelType{BasicType::Character}; }
    static BabelType CString() { return BabelType{BasicType::CString}; }
    static BabelType Void() { return BabelType{BasicType::Void}; }
    static BabelType Indeterminate() { return BabelType{BasicType::Indeterminate}; }
    static BabelType Aggregate(const std::string name, std::deque<std::variant<xyz::indirect<BabelType>, std::tuple<llvm::Constant*, xyz::indirect<BabelType>>>> templates) { return BabelType{AggregateType{name, templates}}; }
    // static BabelType Array(const xyz::indirect<BabelType> inner, size_t size) { return BabelType{ArrayType{inner, size}}; }
    static BabelType Pointer(const xyz::indirect<BabelType> to, const bool pointsToConst) { return BabelType{PointerType{to, pointsToConst}}; }
    static BabelType Optional(const xyz::indirect<BabelType> inner) { return BabelType{OptionalType{inner}}; }

    bool isBasic() const { return std::holds_alternative<BasicType>(type); }
    bool isClass() const { return std::holds_alternative<AggregateType>(type); }
    bool isPointer() const { return std::holds_alternative<PointerType>(type); }
    bool isOptional() const { return std::holds_alternative<OptionalType>(type); }

    // aggregate in the llvm sense, for example an optional (to a non-pointer) is stored as an aggregate
    bool isAggregate() const {
        return std::holds_alternative<AggregateType>(type)
            || (isOptional() && !(*getOptional().inner).isPointer()) ;
    }
    
    BasicType getBasic() const { return std::get<BasicType>(type); }
    AggregateType getAggregate() const { return std::get<AggregateType>(type); }
    PointerType getPointer() const { return std::get<PointerType>(type); }
    OptionalType getOptional() const { return std::get<OptionalType>(type); }
    
    // not directly a type itself, but a helper for easier access, since it's so common
    bool isArray() const { return std::holds_alternative<AggregateType>(type) && std::get<AggregateType>(type).name == "Array"; }
    ArrayType getArray() const {
        std::deque<std::variant<xyz::indirect<BabelType>, std::tuple<llvm::Constant *, xyz::indirect<BabelType>>>> tl = std::get<AggregateType>(type).templateList;
        assert(tl.size() == 2);

        auto inner = std::get<xyz::indirect<BabelType>>(tl[0]);
        auto size = std::get<std::tuple<llvm::Constant *, xyz::indirect<BabelType>>>(tl[1]);
        return {inner, std::get<llvm::Constant*>(size)};
    }

    bool operator==(const BabelType& that) const = default;
};

BabelType BabelType::IntN(unsigned bitWidth) {
    switch (bitWidth) {
        case 8: return BabelType::Int8();
        case 16: return BabelType::Int16();
        case 32: return BabelType::Int32();
        case 64: return BabelType::Int64();
        case 128: return BabelType::Int128();
        default: babel_panic("unrecognized bit width");
    }
}

bool ArrayType::operator==(const ArrayType& that) const {
    return *inner == *that.inner && size == that.size;
}

bool PointerType::operator==(const PointerType& that) const {
    return *to == *that.to && pointsToConst == that.pointsToConst;
}

bool OptionalType::operator==(const OptionalType& that) const {
    return *inner == *that.inner;
}

template <>
struct std::hash<ArrayType> {
    size_t operator()(const ArrayType& a) const {
        size_t seed = 0;
        boost::hash_combine(seed, *a.inner);
        boost::hash_combine(seed, a.size);
        return seed;
    }
};

template <>
struct std::hash<AggregateType> {
    size_t operator()(const AggregateType& a) const {
        size_t seed = 0;
        boost::hash_combine(seed, a.name);
        boost::hash_combine(seed, a.templateList);
        return seed;
    }
};

template <>
struct std::hash<PointerType> {
    size_t operator()(const PointerType& p) const {
        size_t seed = 0;
        boost::hash_combine(seed, *p.to);
        boost::hash_combine(seed, p.pointsToConst);
        return seed;
    }
};

template <>
struct std::hash<OptionalType> {
    size_t operator()(const OptionalType& t) const {
        size_t seed = 0;
        boost::hash_combine(seed, *t.inner);
        return seed;
    }
};
template <>
struct std::hash<BabelType> {
    size_t operator()(const BabelType& t) const {
        return boost::hash_value(t.type);
    }
};

namespace boost {
    template <typename T>
    struct hash<xyz::indirect<T>> {
        std::size_t operator()(const xyz::indirect<T>& v) const {
            return std::hash<xyz::indirect<T>>{}(v);
        }
    };
}

namespace xyz {
    template <typename T>
    std::size_t hash_value(const indirect<T>& v) {
        return std::hash<indirect<T>>{}(v);
    }
}

inline std::size_t hash_value(const ArrayType& a) {
    std::size_t seed = 0;
    boost::hash_combine(seed, *a.inner);
    boost::hash_combine(seed, a.size);
    return seed;
}

inline std::size_t hash_value(const AggregateType& a) {
    std::size_t seed = 0;
    boost::hash_combine(seed, a.name);
    boost::hash_combine(seed, a.templateList);
    return seed;
}

inline std::size_t hash_value(const PointerType& p) {
    std::size_t seed = 0;
    boost::hash_combine(seed, *p.to);
    boost::hash_combine(seed, p.pointsToConst);
    return seed;
}

inline std::size_t hash_value(const OptionalType& t) {
    std::size_t seed = 0;
    boost::hash_combine(seed, *t.inner);
    return seed;
}

inline std::size_t hash_value(const BabelType& t) {
    return boost::hash_value(t.type); // variant hash
}

static std::unique_ptr<llvm::LLVMContext> TheContext;
static std::unique_ptr<llvm::IRBuilder<>> Builder;

llvm::Type *resolveLLVMType(BabelType type) {
    using enum BasicType;

    if (type.isBasic()) {
        switch (type.getBasic()) {
            case Int32:
                return llvm::Type::getInt32Ty(*TheContext);
            case Int8:
                return llvm::Type::getInt8Ty(*TheContext);
            case Int16:
                return llvm::Type::getInt16Ty(*TheContext);
            case Int64:
                return llvm::Type::getInt64Ty(*TheContext);
            case Int128:
                return llvm::Type::getInt128Ty(*TheContext);

            case Float32:
                return llvm::Type::getFloatTy(*TheContext);
            case Float16:
                return llvm::Type::getHalfTy(*TheContext);
            case Float64:
                return llvm::Type::getDoubleTy(*TheContext);
            case Float128:
                return llvm::Type::getFP128Ty(*TheContext);

            case Boolean:
                return llvm::Type::getInt1Ty(*TheContext);

            case CString:
                return llvm::PointerType::getUnqual(llvm::Type::getInt8Ty(*TheContext));
            
            case Character:
                return llvm::Type::getInt8Ty(*TheContext);

            case Void:
                return llvm::Type::getVoidTy(*TheContext);

            case Indeterminate:
                babel_panic("type cannot be auto-deduced, a type annotation is needed");

            default:
                babel_panic("Unknown type");
        }
    } else if (type.isArray()) {
        // size has to be std::unique_ptr<BaseAST>, and then we need to do: type.getArray().size->codegenComptime()->getUniqueInteger().getZExtValue()
        return llvm::ArrayType::get(resolveLLVMType(*type.getArray().inner), type.getArray().size->getUniqueInteger().getZExtValue());
    } else if (type.isPointer()) {
        // return llvm::PointerType::getUnqual(resolveLLVMType(*type.getPointer().to));
        return llvm::PointerType::getUnqual(*TheContext);
    } else if (type.isOptional()) {
        if ((*type.getOptional().inner).isPointer()) {
            return llvm::PointerType::getUnqual(*TheContext);
        } else {
            return llvm::StructType::get(*TheContext, {resolveLLVMType(*type.getOptional().inner), llvm::Type::getInt1Ty(*TheContext)});
        }
    }

    babel_unreachable();
}

std::string getBabelTypeName(BabelType type) {
    using enum BasicType;

    if (type.isBasic()) {
        switch (type.getBasic()) {
            case Int32:     return "int32";
            case Int8:      return "int8";
            case Int16:     return "int16";
            case Int64:     return "int64";
            case Int128:    return "int128";

            case Float32:   return "float32";
            case Float16:   return "float16";
            case Float64:   return "float64";
            case Float128:  return "float128";

            case Boolean:   return "bool";
            case Character: return "char";
            case CString:   return "cstring";
            case Void:      return "void";

            default:
                babel_panic("Unknown type");
        }
    } else if (type.isArray()) {
        return std::format("Array<{}, {}>", getBabelTypeName(*type.getArray().inner), type.getArray().size->getUniqueInteger().getZExtValue());
    } else if (type.isPointer()) {
        return "*" + std::string(type.getPointer().pointsToConst ? "const " : "") + getBabelTypeName(*type.getPointer().to);
    } else if (type.isOptional()) {
        return "?" + getBabelTypeName(*type.getOptional().inner);
    }

    babel_unreachable();
}

std::string formatArgs(const std::deque<BabelType>& args, bool isVarArg) {
    std::vector<std::string> strArgs;
    std::ranges::transform(args, std::back_inserter(strArgs), [](BabelType t) { return getBabelTypeName(t); });

    if (isVarArg)
        strArgs.emplace_back("...");

    return std::format("({})", boost::algorithm::join(strArgs, ", "));
}

bool isBabelInteger(BabelType type) {
    using enum BasicType;
    if (!type.isBasic())
        return false;

    switch (type.getBasic()) {
        case Int8:
        case Int16:
        case Int32:
        case Int64:
        case Int128:
            return true;

        default:
            return false;
    }
}

bool isBabelFloat(BabelType type) {
    using enum BasicType;
    if (!type.isBasic())
        return false;

    switch (type.getBasic()) {
        case Float16:
        case Float32:
        case Float64:
        case Float128:
            return true;

        default:
            return false;
    }
}

bool areComparablePointers(PointerType lhs, PointerType rhs) {
    if (lhs.to->isPointer() && rhs.to->isPointer())
        return areComparablePointers(lhs.to->getPointer(), rhs.to->getPointer());
    
    return *lhs.to == *rhs.to;
}

bool canImplicitCast(BabelType from, BabelType to) {
    if (from == to)
        return true;

    if (from.isPointer() && to.isPointer()) {
        auto preserves_const = [](BabelType from, BabelType to){ return from.getPointer().pointsToConst <= to.getPointer().pointsToConst; };

        if (from.getPointer().to->isPointer() && to.getPointer().to->isPointer()) {
            return preserves_const(from, to) && canImplicitCast(*from.getPointer().to, *to.getPointer().to);
        } else {
            return preserves_const(from, to) && *from.getPointer().to == *to.getPointer().to;
        }
    }

    if (to.isOptional()) {
        return *to.getOptional().inner == from || (from.isOptional() && *from.getOptional().inner == BabelType::Indeterminate());
    }

    std::unordered_map<BabelType, std::vector<BabelType>> ImplicitCastTable = {
        {BabelType::Int8(), {BabelType::Int16(), BabelType::Int32(), BabelType::Int64(), BabelType::Int128(), BabelType::Float16(), BabelType::Float32(), BabelType::Float64(), BabelType::Float128()}},
        {BabelType::Int16(), {BabelType::Int32(), BabelType::Int64(), BabelType::Int128(), BabelType::Float16(), BabelType::Float32(), BabelType::Float64(), BabelType::Float128()}},
        {BabelType::Int32(), {BabelType::Int64(), BabelType::Int128(), BabelType::Float32(), BabelType::Float64(), BabelType::Float128()}},
        {BabelType::Int64(), {BabelType::Int128(), BabelType::Float64(), BabelType::Float128()}},
        {BabelType::Int128(), {BabelType::Float128()}},
        // Character, CString, String
    };
    
    auto it = ImplicitCastTable.find(from);
    if (it == ImplicitCastTable.end()) return false;

    return std::ranges::find(it->second, to) != it->second.end();
}

llvm::Value *performImplicitCast(llvm::Value *val, BabelType from, BabelType to) {
    if (from == to)
        return val;

    if (from.isPointer() && to.isPointer())
        return val;

    if (to.isOptional() && *to.getOptional().inner == from) {
        if ((*to.getOptional().inner).isPointer()) {
            return val;
        } else {
            llvm::Type* type = resolveLLVMType(*to.getOptional().inner);
            llvm::StructType* stype = llvm::StructType::get(*TheContext, {type, llvm::Type::getInt1Ty(*TheContext)});
            return Builder->CreateInsertValue(llvm::ConstantStruct::get(stype, {llvm::PoisonValue::get(type), llvm::ConstantInt::getTrue(llvm::Type::getInt1Ty(*TheContext))}), val, {0});
        }
    }

    if (to.isOptional() && from.isOptional() && *from.getOptional().inner == BabelType::Indeterminate()) {
        if ((*to.getOptional().inner).isPointer()) {
            return llvm::ConstantPointerNull::get(llvm::PointerType::get(*TheContext, 0));
        } else {
            llvm::Type* type = resolveLLVMType(*to.getOptional().inner);
            llvm::StructType* stype = llvm::StructType::get(*TheContext, {type, llvm::Type::getInt1Ty(*TheContext)});
            return llvm::ConstantStruct::get(stype, {llvm::PoisonValue::get(type), llvm::ConstantInt::getFalse(llvm::Type::getInt1Ty(*TheContext))});
        }
    }

    if (isBabelInteger(from) && isBabelInteger(to)) {
        return Builder->CreateSExtOrBitCast(val, resolveLLVMType(to));
    } else if (isBabelInteger(from) && isBabelFloat(to)) {
        return Builder->CreateSIToFP(val, resolveLLVMType(to));
    } else if (isBabelFloat(from) && isBabelFloat(to)) {
        return Builder->CreateFPExt(val, resolveLLVMType(to));
    }

    babel_panic("Cannot perform illegal type cast");
}

#endif /* TYPING_H */
