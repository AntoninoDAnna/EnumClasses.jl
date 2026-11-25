using EnumClasses
using Test

# Definitions must be at top level, so they live in this module.
module Defs
using EnumClasses
@enumclass Fruits apple=1 orange=2 kiwi=3
@enumclass Auto a b c
@enumclass Mixed a b=3 c d=6
@enumclass Unordered b=5 a=1
@enumclass Small::Int16 a b
@enumclass Flag::UInt32 begin
    Fullscreen = 0x00000001
    Maximized  = 0x00000080
end
@enumclass Other::UInt32 P=0x1 Q=0x2
@enumclass Alias a=1 b=1 c=3
@enumclass Earlier a=5 b=a c d=c
@enumclass T=Kind Named::UInt8 x y T
const DOCVALUE = 42
@enumclass MemberDocs begin
    "The first member, see $(DOCVALUE)."
    first
    second
    """
    The third member, with an explicit value.
    """
    third = 10
end
"Documented enumclass"
@enumclass Documented x y
end
using .Defs: Fruits, Auto, Mixed, Unordered, Small, Flag, Other, Documented, Alias, Earlier, Named, MemberDocs

# expand the macro in a fresh module and return the error it throws
macro_error(ex) = try
    m = Module()
    Core.eval(m, :(using EnumClasses))
    Core.eval(m, ex)
    nothing
catch e
    e isa LoadError ? e.error : e
end

@testset "EnumClasses" begin
    @testset "definition" begin
        @test Fruits.T <: EnumClass{Int32}
        @test Fruits.T <: Base.Enum
        @test Small.T <: EnumClass{Int16}
        @test Flag.T <: EnumClass{UInt32}
        @test Int.((Auto.a, Auto.b, Auto.c)) == (0, 1, 2)
        @test Int.((Mixed.a, Mixed.b, Mixed.c, Mixed.d)) == (0, 3, 4, 6)
        @test instances(Fruits.T) == (Fruits.apple, Fruits.orange, Fruits.kiwi)
        @test Fruits.apple isa Fruits.T
        # same member names in different enums do not clash
        @test Auto.a !== Mixed.a
    end

    @testset "constructor" begin
        @test Fruits.T(2) === Fruits.orange
        @test_throws ArgumentError Fruits.T(7)
        @test_throws ArgumentError Mixed.T(5)
    end

    @testset "typemin/typemax" begin
        @test typemin(Fruits.T) === Fruits.apple
        @test typemax(Fruits.T) === Fruits.kiwi
        @test typemin(Unordered.T) === Unordered.a
        @test typemax(Unordered.T) === Unordered.b
    end

    @testset "conversion, ordering, hashing" begin
        @test Int(Fruits.kiwi) == 3
        @test Integer(Small.b) === Int16(1)
        @test Fruits.apple < Fruits.kiwi
        @test hash(Fruits.apple) == hash(Fruits.apple)
        @test hash(Fruits.apple) != hash(Unordered.a)   # same value, different type
        @test Dict(Fruits.apple => 1)[Fruits.apple] == 1
        io = IOBuffer()
        write(io, Fruits.kiwi)
        seekstart(io)
        @test read(io, Fruits.T) === Fruits.kiwi
    end

    @testset "display" begin
        @test string(Fruits.apple) == "apple"
        @test Symbol(Fruits.apple) === :apple
        @test sprint(show, MIME"text/plain"(), Fruits.apple) == "apple::T = 1"
        @test sprint(show, MIME"text/plain"(), Fruits.T) == """
            Enum type Fruits.T <: EnumClass{Int32} with 3 instances:
             Fruits.apple  = 1
             Fruits.orange = 2
             Fruits.kiwi   = 3"""
        @test sprint(show, MIME"text/plain"(), Named.Kind) == """
            Enum type Named.Kind <: EnumClass{UInt8} with 3 instances:
             Named.x = 0x00
             Named.y = 0x01
             Named.T = 0x02"""
        @test sprint(show, MIME"text/plain"(), EnumClass{Int32}) == "EnumClass{Int32}"
        @test endswith(sprint(show, Fruits.apple), "Fruits.apple")
    end

    @testset "aliases" begin
        @test Alias.b === Alias.a
        @test string(Alias.b) == "a"          # the first name is printed
        @test instances(Alias.T) == (Alias.a, Alias.c)
        @test_throws ArgumentError Alias.T(2) # values are not a contiguous range
        @test typemin(Alias.T) === Alias.a && typemax(Alias.T) === Alias.c
        @test sprint(show, MIME"text/plain"(), Alias.T) == """
            Enum type Alias.T <: EnumClass{Int32} with 2 instances:
             Alias.a = 1
             Alias.b = 1
             Alias.c = 3"""
        @test macro_error(:(@enumclass E a=1 b=1)) === nothing
    end

    @testset "reference to earlier member" begin
        @test Earlier.b === Earlier.a
        @test Int(Earlier.c) == 6                 # auto-increment continues from the referenced value
        @test Earlier.d === Earlier.c
        @test macro_error(:(@enumclass E a b=c c)) isa UndefVarError   # only earlier members
    end

    @testset "custom type name" begin
        @test Named.x isa Named.Kind
        @test Named.Kind <: EnumClass{UInt8}
        @test Named.T isa Named.Kind          # `T` is an ordinary member here
        @test Int(Named.T) == 2
        @test sprint(show, MIME"text/plain"(), Named.x) == "x::Kind = 0x00"
        @test macro_error(:(@enumclass T=Kind E a Kind)) isa ArgumentError  # reserved name
        @test macro_error(:(@enumclass T=E E a)) isa ArgumentError          # same as the enum
        @test macro_error(:(@enumclass T=1 E a)) isa ArgumentError
        @test macro_error(:(@enumclass T=Kind)) isa ArgumentError
        @test macro_error(:(@enumclass T=:Kind E a)) === nothing
    end

    @testset "alias option" begin
        m = Module()
        Core.eval(m, :(using EnumClasses))
        Core.eval(m, :(@enumclass alias=Fruit Fruits apple orange))
        @test m.Fruit === m.Fruits.T
        Core.eval(m, :(@enumclass alias=VegKind T=Kind Veg a b))     # options in any order
        @test m.VegKind === m.Veg.Kind
        Core.eval(m, :(@enumclass alias=Fruit Fruits apple orange kiwi))  # re-running is allowed
        @test m.Fruit === m.Fruits.T && length(instances(m.Fruit)) == 3

        Core.eval(m, :(const Taken = 1))
        @test_throws ArgumentError Core.eval(m, :(@enumclass alias=Taken E1 a))   # existing global
        @test_throws ArgumentError Core.eval(m, :(@enumclass alias=sin E2 a))     # imported from Base
        @test_throws ArgumentError Core.eval(m, :(@enumclass alias=Fruit E3 a))   # another enum's alias
        @test m.Taken == 1 && m.Fruit === m.Fruits.T                              # left untouched
        @test !isdefined(m, :E1) && !isdefined(m, :E2) && !isdefined(m, :E3)      # nothing created

        @test macro_error(:(@enumclass alias=E E a)) isa ArgumentError            # same as the enum
        @test macro_error(:(@enumclass alias=1 E a)) isa ArgumentError
        @test macro_error(:(@enumclass alias=A alias=B E a)) isa ArgumentError    # given twice
        @test macro_error(:(@enumclass alias=A)) isa ArgumentError
    end

    @testset "docstring" begin
        @test occursin("Documented enumclass", string(@doc Defs.Documented))
        @test occursin("The first member, see 42.", string(@doc MemberDocs.first))
        @test occursin("explicit value", string(@doc MemberDocs.third))
        @test Int(MemberDocs.third) == 10
        @test Int(MemberDocs.second) == 1
    end

    @testset "bitwise operators" begin
        @test Flag.Fullscreen | Flag.Maximized === 0x00000081
        @test Flag.Fullscreen & Flag.Maximized === 0x00000000
        @test xor(Flag.Fullscreen, Flag.Maximized) === 0x00000081
        @test ~Flag.Fullscreen === 0xfffffffe
        @test 0x00000080 | Flag.Fullscreen === 0x00000081
        @test Flag.Fullscreen | 0x00000080 === 0x00000081
        # different EnumClass types used to be ambiguous
        @test Flag.Fullscreen | Other.Q === 0x00000003
        flag = 0x00000000
        flag |= Flag.Fullscreen | Flag.Maximized
        flag &= ~Flag.Maximized
        @test flag & Flag.Fullscreen != 0
        @test flag & Flag.Maximized == 0
    end

    @testset "indexing" begin
        v = [10, 20, 30]
        @test v[Fruits.orange] == 20
        v[Fruits.kiwi] = 99
        @test v[3] == 99
        @test [1 2; 3 4][Fruits.apple, Fruits.orange] == 2
        @test [1 2; 3 4][2, Fruits.apple] == 3
        @test_throws BoundsError v[Auto.a]   # indexes by value, and Auto.a == 0
    end

    @testset "macro errors" begin
        @test macro_error(:(@enumclass E)) isa ArgumentError
        @test macro_error(:(@enumclass E a b a)) isa ArgumentError        # duplicate name
        @test macro_error(:(@enumclass E a=2 b=1 c)) isa ArgumentError    # auto value collides
        @test macro_error(:(@enumclass E::UInt8 a=255 b)) isa ArgumentError  # overflow
        @test macro_error(:(@enumclass E::UInt8 a=300)) isa ArgumentError    # out of range
        @test macro_error(:(@enumclass E a=1.5)) isa ArgumentError        # non-integer value
        @test macro_error(:(@enumclass E::Float64 a)) isa ArgumentError   # bad base type
        @test macro_error(:(@enumclass E T a)) isa ArgumentError          # reserved name
        @test macro_error(:(@enumclass E a b)) === nothing
    end

    @testset "no method ambiguities" begin
        @test isempty(Test.detect_ambiguities(EnumClasses; recursive=true))
    end
end
