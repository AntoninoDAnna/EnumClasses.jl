# EnumClasses.jl

Scoped enums for Julia, in the spirit of C++'s `enum class`.

`@enumclass` creates an enum whose members live in their own module, so two enums can have members with the same name, and whose members work with bitwise operators, so they can be used as bit flags. It combines ideas from [EnumX.jl](https://github.com/fredrikekre/EnumX.jl) (scoping) and [BitFlags.jl](https://github.com/jmert/BitFlags.jl) (bitwise operations).

Every enum type is a subtype of `EnumClass{T} <: Base.Enum{T}`, so everything that works with Base's `@enum` (`Int(x)`, `instances`, `typemin`/`typemax`, ordering, hashing, `read`/`write`) works here too.

## Installation

```julia
julia> import Pkg

julia> Pkg.add("EnumClasses")
```

## Quick start

```julia
julia> using EnumClasses

julia> @enumclass Fruits apple=1 orange=2 kiwi=3

julia> Fruits.apple
apple::T = 1

julia> Fruits.T
Enum type Fruits.T <: EnumClass{Int32} with 3 instances:
 Fruits.apple  = 1
 Fruits.orange = 2
 Fruits.kiwi   = 3

julia> f(x::Fruits.T) = "I'm a fruit with value $(Int(x))"
f (generic function with 1 method)

julia> f(Fruits.kiwi)
"I'm a fruit with value 3"
```

`@enumclass Fruits ...` defines a module `Fruits` holding the members and the enum type, which is called `Fruits.T`. `Fruits` itself is a module, so it cannot be used as a type: write `Fruits.T` (or define an [alias](#naming-the-type)).

Because each enum is its own module, member names never clash:

```julia
julia> @enumclass Colors red green blue

julia> @enumclass Animals red_panda fox    # no conflict with Colors.red
```

## Defining an enum

```
@enumclass [T=TypeName] [alias=Alias] Name[::BaseType] member1[=value1] member2[=value2] ...
```

### Values and base type

Members without a value count up from the previous one, starting at 0. The base type defaults to `Int32` and can be any primitive integer type. Members can also be listed in a `begin ... end` block:

```julia
julia> @enumclass Level::UInt8 begin
           low
           medium = 5
           high
       end

julia> Level.high
high::T = 0x06
```

Values must fit in the base type, and names must be unique; anything else is an `ArgumentError` when the enum is defined.

### Several names for one value

A value given explicitly may repeat an earlier one, and a value may be the name of an earlier member. Both make the new name an alias of the same instance; the first name is the one used for printing:

```julia
julia> @enumclass Status ok=0 success=ok failure=1 error=1

julia> Status.success === Status.ok
true

julia> Status.T
Enum type Status.T <: EnumClass{Int32} with 2 instances:
 Status.ok      = 0
 Status.success = 0
 Status.failure = 1
 Status.error   = 1
```

A value assigned automatically that collides with an earlier one (as `c` in `a=2 b=1 c`) is still an error, since it is most likely a mistake. Give the member an explicit value to make it an alias.

### Documentation

A docstring before `@enumclass` documents the enum. Inside a `begin ... end` block, a docstring before a member documents that member:

```julia
"""
Status codes returned by the server.
"""
@enumclass Status begin
    "The request succeeded."
    ok = 0
    "The request failed; see the log for details."
    failure = 1
end
```

`?Status` and `?Status.ok` then show these docstrings. Docstrings are evaluated in the module where `@enumclass` is called, so interpolation and `md"..."` strings work as usual.

### Naming the type

The type is called `T` by default. Use the option `T = TypeName` to pick another name; `TypeName` then becomes the one name members cannot use:

```julia
julia> @enumclass T=Kind Shape circle square

julia> Shape.Kind
Enum type Shape.Kind <: EnumClass{Int32} with 2 instances:
 Shape.circle = 0
 Shape.square = 1
```

To refer to the type without the module prefix, ask for an alias with `alias = Alias`. This defines `const Alias = Name.T` in the module where `@enumclass` is called:

```julia
julia> @enumclass alias=Planet Planets mercury venus earth

julia> Planet === Planets.T
true

julia> describe(p::Planet) = "planet $p"
describe (generic function with 1 method)
```

The two options can be combined in any order (`@enumclass T=Kind alias=ShapeKind Shape ...`). Nothing is defined outside the enum's module unless `alias` is given. To avoid overwriting your own definitions, `@enumclass` refuses an alias that is already defined or imported in the calling module; the only exception is an alias created by an earlier definition of the same enum, so you can re-run a definition in the REPL.

## Using the values

```julia
julia> instances(Fruits.T)
(Main.Fruits.apple, Main.Fruits.orange, Main.Fruits.kiwi)

julia> typemin(Fruits.T), typemax(Fruits.T)
(Main.Fruits.apple, Main.Fruits.kiwi)

julia> Fruits.T(2)
orange::T = 2

julia> Fruits.T(7)
ERROR: ArgumentError: Invalid value for Enum Fruits: 7.
```

`instances` lists each value once, even if it has several names. Members compare by value (`Fruits.apple < Fruits.kiwi`), but are never `==` to plain integers: use `Int(x)` or `Integer(x)` to get the number.

### Bit flags

`|`, `&`, `xor`, `nand`, `nor` and `~` accept members, and mix them freely with integers and with members of other enums. The result is a plain integer of the base type:

```julia
julia> @enumclass WindowFlag::UInt32 begin
           Fullscreen = 0x00000001
           Borderless = 0x00000010
           Maximized  = 0x00000080
       end

julia> flags = WindowFlag.Fullscreen | WindowFlag.Maximized
0x00000081

julia> flags & WindowFlag.Maximized != 0
true

julia> flags &= ~WindowFlag.Maximized
0x00000001

julia> flags | WindowFlag.Borderless
0x00000011
```

Because combinations are integers rather than members, they print as numbers, and `@enumclass` does not check that flag values are powers of 2.

### Array indexing

Members can be used as array indices; the index is the member's value:

```julia
julia> @enumclass Axis x=1 y=2 z=3

julia> v = [10.0, 20.0, 30.0];

julia> v[Axis.y]
20.0

julia> v[Axis.z] = 0.5;
```

Remember that values start at 0 by default, which is not a valid index for ordinary arrays.

## Compared with EnumX.jl and BitFlags.jl

- Like `EnumX.@enumx`: members are scoped in a module, the type is `Name.T` (or `T=TypeName`), several names may share a value, a value may name an earlier member, members can have docstrings, and types are shown in the same format.
- Unlike EnumX: `instances` lists each value once, an automatically assigned value that collides with an earlier one is an error, members print as `apple::T = 1`, and members support bitwise operators and indexing.
- Unlike BitFlags: combining flags gives a plain integer, not a value of the flag type, so combinations do not print as `(a | b)` and the constructor only accepts single members.

## Running the tests

```julia
julia> import Pkg

julia> Pkg.test("EnumClasses")
```
