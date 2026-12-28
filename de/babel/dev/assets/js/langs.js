// libraries: jquery
// arguments: $

// Language picker setup
$(document).ready(function () {
  // onchange callback
  $("#documenter-langpicker").change(function langpick_callback(ev) {
    var langname = $("#documenter-langpicker option:selected").attr("value");
    if (langname === "auto") {
      window.localStorage.removeItem("documenter-lang");
    } else {
      window.localStorage.setItem("documenter-lang", langname);
    }
    // We re-use the global function from langswap.js to actually do the swapping.
    set_lang_from_local_storage();
  });

  // Make sure that the langpicker displays the correct lang when the lang is retrieved
  // from localStorage
  if (typeof window.localStorage !== "undefined") {
    var theme = window.localStorage.getItem("documenter-lang");
    if (theme !== null) {
      $("#documenter-langpicker option").each(function (i, e) {
        e.selected = e.value === theme;
      });
    }
  }
});