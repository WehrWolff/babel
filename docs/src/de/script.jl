import Markdown

const libconfig = joinpath(@__DIR__, !Sys.isapple() ? "../../../build/libconfig.so" : "../../../build/libconfig.dylib")

const BABEL_VERSION_MAJOR = @ccall libconfig.expose_babel_version_major()::Cint
const BABEL_VERSION_MINOR = @ccall libconfig.expose_babel_version_minor()::Cint
const BABEL_VERSION_PATCH = @ccall libconfig.expose_babel_version_patch()::Cint
const BABEL_VERSION_STRING = unsafe_string(@ccall libconfig.expose_babel_version_string()::Cstring)
const BABEL_VERSION_SPECIFIER = unsafe_string(@ccall libconfig.expose_babel_version_specifier()::Cstring)
const BABEL_FULL_VERSION = unsafe_string(@ccall libconfig.expose_babel_full_version()::Cstring)

io = IOBuffer()
release = isempty(BABEL_VERSION_SPECIFIER)
v = "$(BABEL_VERSION_MAJOR).$(BABEL_VERSION_MINOR)"
print(io, """
    # Babel $(v) Dokumentation

    Willkommen bei der Dokumentation zu Babel $(v).

    """)
if !release
    print(io,"""
        !!! warning "In Arbeit!"
            Diese Dokumentation bezieht sich auf eine noch nicht veröffentlichte Entwicklerversion von Babel.
        """)
end

# print(io, "Please read the [release notes](NEWS.md) to see what has changed since the last release.")

file = "TheBabelProgrammingLanguage.pdf"
path = "$(file)"

print(io,"""
    !!! note
        Die Dokumentation ist auch im PDF-Format verfügbar: [$file]($path).
    """)

res = Markdown.parse(String(take!(io)))