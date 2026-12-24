using Documenter
using Documenter.DOM: DOM, @tags

using Logging

import Documenter.Remotes.GitHub
import Documenter.GitHubActions

import Documenter.HTMLWriter: HTMLWriter, render_navbar, render_settings, render_html

struct WarningInterceptor <: AbstractLogger
    parent::AbstractLogger
end

# Forward level checks and min_enabled_level to the parent logger
Logging.min_enabled_level(l::WarningInterceptor) = Logging.min_enabled_level(l.parent)
Logging.shouldlog(l::WarningInterceptor, level, _module, group, id) = Logging.shouldlog(l.parent, level, _module, group, id)

# Intercept the log message
function Logging.handle_message(l::WarningInterceptor, level, message, _module, group, id, file, line; kwargs...)
    # Pass non-warnings (@info, @error, etc.) through normally
    level != Logging.Warn && @goto passthrough

    msg_no_landing = "Can't generate landing page (index.html): src/index.md missing"
    doc_default_assets = [
        "build/assets/themeswap.js",
        "build/assets/warner.js",
        "build/assets/themes/documenter-light.css",
        "build/assets/themes/documenter-dark.css",
        "build/assets/themes/catppuccin-latte.css",
        "build/assets/themes/catppuccin-frappe.css",
        "build/assets/themes/catppuccin-macchiato.css",
        "build/assets/themes/catppuccin-mocha.css"
    ]

    # suppress expected warnings, that are irrelevant
    if message == msg_no_landing && haskey(kwargs, Symbol("keys(doc.blueprint.pages)"))
        pages = kwargs[Symbol("keys(doc.blueprint.pages)")]
        isempty(pages) && @goto passthrough
        
        # Only the en build will write the root landing page (build/index.html),
        # all other translations write their pages in subdirs (e.g. build/de/).
        # Documenter warns about the missing root landing page during those individual runs.
        any(lang -> all(startswith("$lang/"), pages), SUPPORTED_LANGS) && return
    elseif any(file -> message == "overwriting '$file'.", doc_default_assets)
        # All language builds use the same output directory, but Documenter sees
        # them as separate builds, so each generates the default assets.
        # Later builds warn when those are already present and get overwritten.
        return
    end

    @label passthrough
    Logging.handle_message(l.parent, level, message, _module, group, id, file, line; kwargs...)
end

# single source of truth used in Julia and JS assets (hence the semicolon)
const SUPPORTED_LANGS = ["en", "de"];
lines = readlines(joinpath(@__DIR__, "src/assets/js/langswap.js"))
lines[1] = readlines(@__FILE__)[(@__LINE__) - 2]
write(joinpath(@__DIR__, "src/assets/js/langswap.js"), join(lines, "\n"))

# Ensure en is last (important for pdf runs)
push!(SUPPORTED_LANGS, popfirst!(SUPPORTED_LANGS))
last(SUPPORTED_LANGS) != "en" && @error "English must be built last for PDF handling."

const SUPPORTED_FORMATS = ["pdf", "web"]

const NAV_TRANSLATIONS = Dict(
    "de" => Dict(
        "Babel Documentation" => "Babel Dokumentation",
        "Manual" => "Handbuch",
    ),
)

const Manual = [
    "manual/getting-started.md",
    "manual/variables.md",
    "manual/types.md",
    "manual/numbers.md",
    "manual/pointers.md",
    "manual/arrays.md",
    "manual/control-flow.md"
]

const TEMPORARY_FILES = []
function language_pages(fmt, lang)
    labels = get(NAV_TRANSLATIONS, lang, Dict())
    translate(key) = get(labels, key, key) # key is in english, so its the fallback

    function page(path)
        lang == "en" && return path

        translated = joinpath(lang, path)
        translated_path = joinpath(@__DIR__, "src", translated)

        isfile(translated_path) && return translated

        # Create temporary English fallback
        english_path = joinpath(@__DIR__, "src", path)
        mkpath(dirname(translated_path))

        warning = """
        !!! warning "Not yet translated"
            This page is only available in English right now.
        """

        content = read(english_path, String)
        content = replace(content, "../assets/" => "../../assets/")
        content = replace(content, r"(?m)^# .*$" => heading -> heading * "\n\n" * warning; count=1)

        write(translated_path, content)
        push!(TEMPORARY_FILES, translated_path)

        return translated
    end

    manual = [page(p) for p in Manual]

    if "pdf" == fmt
        return [
            translate("Manual") => [page("index.md"), manual...],
        ]
    else
        return [
            translate("Babel Documentation") => page("index.md"),
            translate("Manual") => manual,
        ]
    end
end

# specialization of HTMLWriter.render_navbar(ctx, navnode, edit_page_link::Bool) 
# specialization has priority, so this function is called instead
# we use this so we can inject our translation icon into the navbar
function render_navbar(ctx::HTMLWriter.HTMLContext, navnode, edit_page_link::Bool)
    @tags header a
    
    navbar = invoke(render_navbar, Tuple{Any, Any, Bool}, ctx, navnode, edit_page_link)

    navbar_left  = navbar.nodes[1]
    breadcrumb   = navbar.nodes[2]
    navbar_right = navbar.nodes[3]

    # Inject our own Translate icon
    insert!(
        navbar_right.nodes,
        4,
        a[
            "#documenter-translator-button.docs-navbar-link.fa-solid.fa-language",
            :href => "#", :title => "Translate",
        ]
    )

    # Construct the main <header> node that should be the first element in div.docs-main
    return header[".docs-navbar"](navbar_left, breadcrumb, navbar_right)
end

# Renders the modal translation dialog
function render_translator()
    @tags div header section footer p button hr select option label

    autonyms = Dict(
        "de" => "Deutsch",
        "en" => "English"
    )

    lang_selector = p(
        label[".label"]("Translation"),
        div[".select"](
            select["#documenter-langpicker"](
                option[:value => "auto"]("Automatic (Browser)"),
                (option[:value => lang](autonyms[lang]) for lang in sort(SUPPORTED_LANGS; by = lang -> autonyms[lang]))...
            )
        )
    )

    return div["#documenter-translator.modal"](
        div[".modal-background"],
        div[".modal-card"](
            header[".modal-card-head"](
                p[".modal-card-title"]("Choose preferred language"),
                button[".delete"]()
            ),
            section[".modal-card-body"](
                lang_selector,
                hr(),
                p("Your selection is remembered in this browser. Changing it applies the translation immediately.")
            ),
            footer[".modal-card-foot"]()
        )
    )
end

# specialization of HTMLWriter.render_html(ctx, head, sidebar, navbar, article, footer, extras)
# specialization has priority, so this function is called instead
# we use this to inject our custom translator modal
function render_html(ctx::HTMLWriter.HTMLContext, head, sidebar, navbar, article, footer, extras)
    @tags html body div
    return DOM.HTMLDocument(
        html[:lang => ctx.settings.lang](
            head,
            body(
                div["#documenter"](
                    sidebar,
                    div[".docs-main"](navbar, article, footer),
                    render_settings(),
                    render_translator()
                ),
            ),
            extras...
        )
    )
end

if "noclean" ∉ ARGS
    rm(joinpath(@__DIR__, "build"); recursive = true, force = true)
end

for (fmt, lang) in Iterators.product(SUPPORTED_FORMATS, SUPPORTED_LANGS)
    with_logger(WarningInterceptor(current_logger())) do; try
        FORMAT = if "pdf" == fmt
            Documenter.LaTeX()
        else
            Documenter.HTML(;
                lang = lang,
                prettyurls = ("deploy" in ARGS),
                canonical = ("deploy" in ARGS) ? "https://wehrwolff.github.io/babel/dev" : nothing,
                assets = [
                    Documenter.HTMLWriter.asset(
                        "https://code.jquery.com/jquery-3.7.1.min.js"
                    ),
                    "assets/js/langs.js",
                    "assets/js/langswap.js",
                    "assets/js/translate.js",
        
                    # use font awesome 7 icons instead of the default 6
                    Documenter.HTMLWriter.asset(
                        "https://cdnjs.cloudflare.com/ajax/libs/font-awesome/7.3.1/css/all.min.css"
                    )
                ],
                collapselevel = 1,
                sidebar_sitename = true,
                warn_outdated = true,
                inventory_version = "0.0",
                footer = "Powered by [Documenter.jl](https://github.com/JuliaDocs/Documenter.jl) and the [Babel Programming Language](https://github.com/WehrWolff/babel).",
            )
        end

        makedocs(;
            source = "src",
            build = "build",
            clean = false,
            repo = GitHub("WehrWolff", "babel"),
            checkdocs = :none,
            format = FORMAT,
            sitename = "The Babel Programming Language",
            authors = "WehrWolff",
            pages = language_pages(fmt, lang),
            pagesonly = true
        )

        if "pdf" == fmt && lang != "en"
            mv(
                joinpath(@__DIR__, "build/TheBabelProgrammingLanguage.pdf"),
                joinpath(@__DIR__, "build/$lang/TheBabelProgrammingLanguage.pdf"),
                ;force = true
            )
        end
    finally
        foreach(file -> rm(file; force = true), TEMPORARY_FILES)

        # Remove any leftover parent dirs
        dirs = unique(dirname.(TEMPORARY_FILES))
        for dir in sort!(dirs; by=length, rev=true)
            isdir(dir) && isempty(readdir(dir)) && rm(dir)
        end

        empty!(TEMPORARY_FILES)
    end; end #with_logger WarningInterceptor
end

if "deploy" in ARGS
    deploydocs(
        repo = "github.com/WehrWolff/babel.git",
        devbranch = "main",
        target = "build",
        branch = "gh-pages",
        deploy_config = GitHubActions(),
        versions = ["v#.#"],
    )
else
    @info "Skipping deployment ('deploy' not passed)"
end
