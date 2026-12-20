// libraries: jquery
// arguments: $

// Modal settings dialog
$(document).ready(function () {
  var translator = $("#documenter-translator");
  $("#documenter-translator-button").click(function () {
    translator.toggleClass("is-active");
  });
  // Close the dialog if X is clicked
  $("#documenter-translator button.delete").click(function () {
    translator.removeClass("is-active");
  });
  // Close dialog if ESC is pressed
  $(document).keyup(function (e) {
    if (e.keyCode == 27) translator.removeClass("is-active");
  });
});