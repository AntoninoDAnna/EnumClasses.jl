module EnumClasses

import Core.Intrinsics.bitcast
using Base.Enums: basetype
export EnumClass, @enumclass

function namemap end
function symbol_map end

@doc """
    EnumClass{T} <: Base.Enum{T} where {T<Integer}

Abstract supertype for all the scoped enum defined with [`@enumclass`](@ref).
    """
abstract type EnumClass{T} <: Base.Enum{T} end

Base.Symbol(x::EnumClass) = namemap(typeof(x))[Integer(x)]::Symbol

function _symbol(x::EnumClass)
    names = namemap(typeof(x))
    x = Integer(x)
    get(() -> Symbol("<invalid #$x>"), names, x)::Symbol
end

Base.print(io::IO, x::EnumClass) = print(io, _symbol(x))

function Base.show(io::IO, x::EnumClass)
    sym = _symbol(x)
    if !(get(io, :compact, false)::Bool)
        from = get(io, :module, Main)
        def = parentmodule(typeof(x))
        if from === nothing || !Base.isvisible(sym, def, from)
            show(io, def)
            print(io, ".")
        end
    end
    print(io, sym)
end

function Base.show(io::IO, ::MIME"text/plain", x::EnumClass)
    print(io, x, "::")
    show(IOContext(io, :compact => true), typeof(x))
    print(io, " = ")
    show(io, Integer(x))
end

# same layout as EnumX:
#   Enum type Fruits.T <: EnumClass{Int32} with 3 instances:
#    Fruits.apple  = 1
#    ...
function Base.show(io::IO, m::MIME"text/plain", t::Type{<:EnumClass})
    if !isconcretetype(t)
        invoke(show, Tuple{IO, MIME"text/plain", Type}, io, m, t)
        return
    end
    scope = nameof(parentmodule(t))
    n = length(instances(t))
    entries = [string(scope, ".", sym) => v for (sym, v) in symbol_map(t)]
    width = maximum(e -> textwidth(e.first), entries; init=0)
    print(io, "Enum type ", scope, ".", nameof(t), " <: EnumClass{", basetype(t), "} with ",
          n, " instance", n == 1 ? "" : "s", n > 0 ? ":" : "")
    for (name, v) in entries
        print(io, "\n ", rpad(name, width), " = ")
        show(io, v)
    end
end


import Base: |, &, xor, nand,nor

for op in (:|,:&,:xor,:nand,:nor)
    # covers same-type and mixed-type EnumClass arguments; without it the two
    # methods below are ambiguous when both arguments are EnumClasses
    @eval $(op)(x::T1,y::T2) where {T1<:EnumClass,T2<:EnumClass} = $(op)(basetype(T1)(x),basetype(T2)(y))
    @eval $(op)(x::T,y) where {T<:EnumClass} = $(op)(basetype(T)(x),y)
    @eval $(op)(x,y::T) where {T<:EnumClass} = $(op)(x,basetype(T)(y))
end

Base.:~(x::T) where {T<:EnumClass} = Base.:~(basetype(T)(x))

Base.to_index(I::EnumClass) = Base.to_index(Int(I))


@noinline arg_error(x) = throw(ArgumentError(x))

# Throw unless `alias` is free in module `m`, or is the alias left by an earlier
# definition of the same EnumClass `name` (e.g. when re-running it in the REPL).
function check_alias(m::Module, alias::Symbol, name::Symbol)
    isdefined(m, alias) || return nothing
    v = getglobal(m, alias)
    if v isa DataType && v <: EnumClass && nameof(parentmodule(v)) === name &&
       parentmodule(parentmodule(v)) === m
        return nothing
    end
    arg_error(LazyString("cannot define alias ", alias, " for EnumClass ", name, ": `",
                         alias, "` is already defined in module ", m))
end

# generate code to test whether expr is in the given set of values
function membershiptest(expr, values)
    lo, hi = extrema(values)
    if length(values) == hi - lo + 1
        :($lo <= $expr <= $hi)
    elseif length(values) < 20
        foldl((x1,x2)->:($x1 || ($expr == $x2)), values[2:end]; init=:($expr == $(values[1])))
    else
        :($expr in $(Set(values)))
    end
end


"""
    @enumclass [T=TypeName] [alias=Alias] Name[::BaseType] value1[=x] value2[=y]

Create a `EnumClass{Basetype}` subtype with name `Name` and enum member values of `value1` and `value2` with optional assigned values of `x` and `y`, respectively. `EnumClass` differs from regular `Enum` in being scoped in a Module called `Name`. So to refer to `value1` one as to call `Name.value1`.
A value can also be the name of an earlier member (`b = a`), which makes `b` an alias of `a`.
Several names can share a value if the value is given explicitly (`b = 1` after `a = 1`): they are
the same instance, and the first name is the one used for printing. An automatically assigned value
that collides with an earlier one is an error.
The main throwback of this implementation is that `Name`, being the name of the module, cannot be used as a type. The type of the enum members is `Name.T`, so `T` cannot be used as a member name.
Members defined in a `begin ... end` block can be documented by putting a docstring on the line before them.
The type can be given another name with the optional first argument `T = TypeName`: `@enumclass T=Kind Fruit apple orange` defines the type `Fruit.Kind`, and then `Kind` is the reserved member name.
With the optional argument `alias = Alias`, the type is also available in the calling module as `Alias`: `@enumclass alias=Fruit Fruits apple orange` defines `const Fruit = Fruits.T`. The alias must not already be defined (or imported) in the calling module, except by an earlier definition of the same EnumClass.

# Examples

```@jldoctest
julia> @enumclass Fruits apple=1 orange=2 kiwi=3

julia> f(x::Fruits.T) = "I'm a Fruit with value: \$(Int(x))"
f (generic function with 1 method)

julia> f(Fruits.apple)
"I'm a Fruit with: 1"

julia> Fruits.apple
apple::T = 1

julia> Fruits.T
Enum type Fruits.T <: EnumClass{Int32} with 3 instances:
 Fruits.apple  = 1
 Fruits.orange = 2
 Fruits.kiwi   = 3

julia> print(typeof(Fruits.apple))
Main.Fruits.T

```
WindowFlag.
`@enumclass` can be also used as bitflags.
```@jldoctest

julia> @enumclass WindowFlag::UInt32 begin
           Fullscreen         =  0x00000001
           #...
           Maximized          =  0x00000080
           #...
       end

julia> flag::UInt32 = 0x0;

julia> flag |= WindowFlag.Fullscreen | WindowFlag.Maximized
0x00000081

julia> is_fullscreen = (flag & WindowFlag.Fullscreen)!=0x0
true

julia> is_maximixed = (flag & WindowFlag.Maximized) != 0x0
true

julia> #unset WindowFlag.Maximized
       flag = flag & (~WindowFlag.Maximized)

0x00000001

julia> is_fullscreen = (flag & WindowFlag.Fullscreen)!=0x0
true

julia> is_maximixed = (flag & WindowFlag.Maximized) != 0x0
false
```
"""
macro enumclass(args::Union{Symbol,Expr}...)
    # options come before the name, in any order:
    #   T = TypeName     name of the generated type (default `T`)
    #   alias = Alias    also define `const Alias = Name.TypeName` in the calling module
    _T = :T
    alias = nothing
    args = Any[args...]
    given = Set{Symbol}()
    while !isempty(args) && Meta.isexpr(args[1], :(=), 2) && args[1].args[1] in (:T, :alias)
        opt = popfirst!(args)
        key = opt.args[1]
        val = opt.args[2] isa QuoteNode ? opt.args[2].value : opt.args[2]
        key in given && arg_error(LazyString("option ", key, " given more than once for EnumClass"))
        push!(given, key)
        if !isa(val,Symbol) || !Base.isidentifier(val)
            arg_error(LazyString("invalid ", key === :T ? "type name" : "alias", " for EnumClass: ", opt))
        end
        key === :T ? (_T = val) : (alias = val)
    end
    isempty(args) && arg_error("no name given for EnumClass")
    T = popfirst!(args)
    syms = args
    isempty(syms) && arg_error(LazyString("no arguments given for EnumClass ", T))

    basetype = Int32;
    typename = T;
    if isa(T,Expr) && T.head === :(::) && length(T.args) == 2 && isa(T.args[1],Symbol)
        # this deal with type defined as Train::Int64
        typename = T.args[1]
        basetype = Core.eval(__module__,T.args[2])
        if !isa(basetype, DataType) || !(basetype<:Integer) || !(isbitstype(basetype))
            arg_error(
                LazyString("invalid base type for EnumClass ", typename, ", ",T,"=::",basetype,"; basetype must be an integer primitive type"))
        end
    elseif !isa(T,Symbol)
        arg_error(LazyString("Invalid type expression for EnumClass ",T))
    end
    if _T === typename
        arg_error(LazyString("invalid type name for EnumClass ", typename, "; the type cannot have the same name as the EnumClass"))
    end
    if alias === typename
        arg_error(LazyString("invalid alias for EnumClass ", typename, "; the alias cannot have the same name as the EnumClass"))
    end
    names = Vector{Symbol}()
    values = Vector{basetype}()
    seen = Set{Symbol}()
    namemap = Dict{basetype,Symbol}()
    lo = hi = i  =  zero(basetype)
    docs = Expr[]

    if length(syms) == 1 && syms[1] isa Expr && syms[1].head === :block
        syms = syms[1].args
    end
    for s in syms
        s isa LineNumberNode && continue
        explicit = false
        # a docstring before a member, inside a begin ... end block, documents that member
        doc_expr = nothing
        if Meta.isexpr(s, :macrocall, 4) &&
           (s.args[1] == GlobalRef(Core, Symbol("@doc")) || s.args[1] === Symbol("@doc"))
            doc_expr = s
            # evaluate the docstring in the caller's module, so interpolation and
            # string macros (md"...") see the caller's bindings
            doc_expr.args[3] = Core.eval(__module__, doc_expr.args[3])
            s = s.args[4]
        end
        if isa(s,Symbol)
            if i == typemin(basetype) && !isempty(values)
                # i start at zero(basetype), so if it get to be typemin
                # it mean that we had an overflow
                arg_error(LazyString("overflow in value \"", s, "\" of EnumClass"))
            end
        elseif isa(s,Expr) &&
               (s.head === :(=) || s.head == :kw) &&
               length(s.args) ==2 && isa(s.args[1],Symbol)
            # value given explicitly: `a = 10`, or `b = a` to reuse an earlier member's value
            rhs = s.args[2]
            idx = rhs isa Symbol ? findfirst(==(rhs), names) : nothing
            i = idx === nothing ? Core.eval(__module__, rhs) : values[idx]

            if !isa(i, Integer)
                    arg_error(LazyString("invalid value for EnumClass ", typename, ", ", s, "; values must be integers"))
            end
            if !(typemin(basetype) <= i <= typemax(basetype))
                arg_error(LazyString("invalid value for EnumClass ", typename, ", ", s, "; value ", i, " does not fit in ", basetype))
            end
            i = convert(basetype, i)
            s = s.args[1]
            explicit = true
        else
            arg_error(LazyString("invalid argument for EnumClass ", typename, ": ", s))
        end
        s = s::Symbol
        if !Base.isidentifier(s)
            arg_error(LazyString("invalid name for EnumClass ", typename, "; \"",s,"\" is not a valid identifier"))
        end
        if s === _T
            arg_error(LazyString("invalid name for EnumClass ", typename, "; \"",s,"\" is reserved for the EnumClass type"))
        end
        if s in seen
            arg_error(LazyString("name \"", s, "\" in EnumClass ", typename, " is not unique"))
        end
        # an explicitly repeated value makes an alias; an automatically
        # assigned one that collides is most likely a mistake
        if !explicit && haskey(namemap,i)
            arg_error(LazyString("both ",s," and ", namemap[i]," have value ", i, " in EnumClass ", typename,
                                 "; give ", s, " an explicit value to make it an alias"))
        end

        haskey(namemap,i) || (namemap[i] = s)   # the first name is the one printed
        push!(names, s)
        push!(values, i)
        push!(seen,s)
        if doc_expr !== nothing
            doc_expr.args[4] = s   # document the constant, not the `name = value` expression
            push!(docs, doc_expr)
        end
        if length(values) == 1
            lo = hi = i
        else
            hi = max(hi,i)
            lo = min(lo,i)
        end
        i += oneunit(i)
    end
    blk = quote
        primitive type $(esc(_T)) <: EnumClass{$(basetype)} $(sizeof(basetype) * 8) end
        function $(esc(_T))(x::Integer)
            $(membershiptest(:x,unique(values))) || throw(ArgumentError("Invalid value for Enum $($(QuoteNode(typename))): $(x)."))
            return bitcast($(esc(_T)), convert($(basetype),x))
        end
        EnumClasses.namemap(::Type{$(esc(_T))}) = $(esc(namemap))
        EnumClasses.symbol_map(::Type{$(esc(_T))}) = $(esc([n => v for (n, v) in zip(names, values)]))
        Base.typemin(x::Type{$(esc(_T))}) = $(esc(_T))($lo)
        Base.typemax(x::Type{$(esc(_T))}) = $(esc(_T))($hi)
        let type_hash = hash($(esc(_T)))
            # Use internal `_enum_hash` to allow users to specialize
            # `Base.hash` for their own enum types without overwriting the
            # method we would define here. This avoids a warning for
            # precompilation.
            Base.Enums._enum_hash(x::$(esc(_T)), h::UInt) = hash(type_hash, hash(Integer(x), h))
        end
        let inst = (Any[ $(esc(_T))(v) for v in $(unique(values))]...,)
            Base.instances(::Type{$(esc(_T))}) = inst
        end
    end
    for (sym, i) in zip(names, values)
        push!(blk.args,:(const $(esc(sym)) = $(esc(_T))($i)))
    end
    for doc_expr in docs
        push!(blk.args, esc(doc_expr))
    end
    mdoc = Expr(:block,Expr(:meta,:doc),esc(typename))
    modexpr = Expr(:module,false,esc(typename),blk)
    alias === nothing && return Expr(:toplevel, modexpr, mdoc, nothing)
    # the check runs before the module is created, so a clash leaves nothing behind
    check = :($check_alias($__module__, $(QuoteNode(alias)), $(QuoteNode(typename))))
    aliasdef = :(const $(esc(alias)) = $(Expr(:., esc(typename), QuoteNode(_T))))
    return Expr(:toplevel, check, modexpr, mdoc, aliasdef, nothing)
end

end
