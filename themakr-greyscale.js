// Greyscale option below pkgdown's light/dark/auto control. It is independent
// of the colour mode: when ticked, the whole page is drawn in grey with raised
// contrast. The choice is kept in localStorage for every site of the origin.
(function () {
  "use strict";

  var key = "greyscale-mode";
  var root = document.documentElement;
  var on = false;
  try { on = window.localStorage.getItem(key) === "on"; } catch (e) {}
  root.classList.toggle(key, on);

  var icon = '<span class="themakr-mode" aria-hidden="true">' +
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
    'stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' +
    '<path d="M12 3s-6 6.5-6 11a6 6 0 0 0 12 0c0-4.5-6-11-6-11Z"/>' +
    '<path fill="currentColor" d="M12 20a6 6 0 0 1-6-6c0-2 1.2-4.4 ' +
    '2.6-6.4L12 20Z"/></svg></span>';

  function addItem() {
    var menu = document.querySelector('[aria-labelledby="dropdown-lightswitch"]');
    if (!menu || menu.querySelector(".themakr-greyscale")) return;

    var divider = document.createElement("li");
    divider.innerHTML = '<hr class="dropdown-divider">';
    var item = document.createElement("li");
    var button = document.createElement("button");
    button.type = "button";
    button.className = "dropdown-item themakr-greyscale";
    button.setAttribute("role", "menuitemcheckbox");
    button.setAttribute("aria-checked", String(on));
    button.title = "Greyscale with high contrast";
    button.innerHTML = icon + " Greyscale";
    // Keep the menu open so the tick shows the new state.
    button.addEventListener("click", function (event) {
      event.preventDefault();
      event.stopPropagation();
      on = !on;
      try { window.localStorage.setItem(key, on ? "on" : "off"); } catch (e) {}
      root.classList.toggle(key, on);
      button.setAttribute("aria-checked", String(on));
    });
    item.appendChild(button);
    menu.appendChild(divider);
    menu.appendChild(item);
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", addItem);
  } else {
    addItem();
  }
})();
