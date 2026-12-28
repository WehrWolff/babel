using Documenter
using Documenter.DOM: DOM, @tags

import Documenter.Remotes.GitHub
import Documenter.GitHubActions

import Documenter.HTMLWriter: HTMLWriter, render_navbar, render_settings, render_html

# single source of truth used in Julia and JS assets (hence the semicolon)
const SUPPORTED_LANGS = ["en", "de"];
lines = readlines(joinpath(@__DIR__, "src/assets/js/langswap.js"))
lines[1] = readlines(@__FILE__)[(@__LINE__) - 2]
write(joinpath(@__DIR__, "src/assets/js/langswap.js"), join(lines, "\n"))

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

        translated_path = joinpath(@__DIR__, "src", lang, path)
        isfile(translated_path) && return path

        # Create temporary English fallback
        english_path = joinpath(@__DIR__, "src", path)
        mkpath(dirname(translated_path))

        warning = """
        !!! warning "Not yet translated"
            This page is only available in English right now.
        """

        content = read(english_path, String)
        content = replace(content, r"(?m)^# .*$" => heading -> heading * "\n\n" * warning; count=1)

        write(translated_path, content)
        push!(TEMPORARY_FILES, translated_path)

        return path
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
    try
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
                footer = "Powered by [Documenter.jl](https://github.com/JuliaDocs/Documenter.jl) and the [Babel Programming Language](https://github.com/WehrWolff/babel).\nThe content on this website is made available under the [Creative Commons Zero v1.0 Universal license](https://creativecommons.org/publicdomain/zero/1.0/).",
            )
        end

        if lang != "en"
            # Sync shared assets into the langs source tree
            shared_assets = joinpath(@__DIR__, "src", "assets")
            lang_assets = joinpath(@__DIR__, "src", lang, "assets")
            cp(shared_assets, lang_assets; force = true)
        end

        makedocs(;
            source = lang != "en" ? "src/$lang" : "src",
            build = "build/$lang",
            clean = false,
            repo = GitHub("WehrWolff", "babel"),
            checkdocs = :none,
            format = FORMAT,
            sitename = "The Babel Programming Language",
            authors = "WehrWolff",
            pages = language_pages(fmt, lang),
            pagesonly = true
        )
    finally
        # clear temp files created as placeholders when no translation existed
        foreach(file -> rm(file; force = true), TEMPORARY_FILES)

        # Remove any leftover parent dirs
        dirs = unique(dirname.(TEMPORARY_FILES))
        for dir in sort!(dirs; by=length, rev=true)
            isdir(dir) && isempty(readdir(dir)) && rm(dir)
        end

        empty!(TEMPORARY_FILES)

        # also remove copied assets
        rm(joinpath(@__DIR__, "src", lang, "assets"); recursive = true, force = true)
    end
end

(
    # remove lang subdirs in en (since en includes the others)
    readdir(joinpath(@__DIR__, "build/en"), join = true)
    |> filter(isdir)
    |> filter(d -> basename(d) in SUPPORTED_LANGS)
    |> ds -> rm.(ds; recursive = true, force = true)
)

for lang in SUPPORTED_LANGS
    if "deploy" in ARGS
        deploydocs(
            repo = "github.com/WehrWolff/babel.git",
            devbranch = "main",
            target = "build/$lang",
            deploy_repo = "github.com/WehrWolff/wehrwolff.github.io.git",
            dirname = lang != "en" ? "$lang/babel" : "babel",
            branch = "gh-pages",
            deploy_config = GitHubActions(),
            versions = ["v#.#"],
        )
    else
        @info "Skipping $lang deployment ('deploy' not passed)"
    end
end
