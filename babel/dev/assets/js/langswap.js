const SUPPORTED_LANGS = ["en", "de"];

// Small function to quickly swap out langs. Gets put into the <head> tag..
function set_lang_from_local_storage(isManual) {  
  // TODO: check this again
  // language explicitly set in url takes precedence
  if (typeof isManual !== "undefined" && isManual)
    return;

  // Initialize the lang to null, which means default
  var lang = null;
  // If the browser supports the localstorage and is not disabled then try to get the
  // documenter lang
  if (window.localStorage != null) {
    // Get the user-picked lang from localStorage. May be `null`, which means the default
    // lang.
    lang = window.localStorage.getItem("documenter-lang");
  }
  // Check the users language preference
  var langPreference = navigator.languages ? navigator.languages[0] : navigator.language;
  // Remove region/country code
  langPreference = langPreference.split('-')[0];

  // default to automatic browser lang resolution
  lang = lang != null ? lang : langPreference;

  var url = window.location.pathname;
  var first = window.location.pathname.split('/').find(e => e != "");

  if (SUPPORTED_LANGS.includes(first) && lang !== "en") { // /de/path -> /ru/path
    url = url.replace(first, lang);
  } else if (SUPPORTED_LANGS.includes(first)) { // /de/path -> /path (as en is default)
    url = url.replace('/' + first, "");
  } else if (lang !== "en") { // /path -> /de/path
    url = '/' + lang + url;
  } // else the url is fine as is

  // redirect to corresponding translation page
  window.location.replace(url);
}
set_lang_from_local_storage(true);