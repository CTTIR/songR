
/*!
 * Color mode toggler for Bootstrap's docs (https://getbootstrap.com/)
 * Copyright 2011-2023 The Bootstrap Authors
 * Licensed under the Creative Commons Attribution 3.0 Unported License.
 * Updates for {pkgdown} by the {bslib} authors, also licensed under CC-BY-3.0.
 */

// Based on pkgdown 2.2.1; keep theme controls usable when storage is denied.
// Use a single icon per option, including sites with custom navigation lists.
document.addEventListener('DOMContentLoaded', () => {
  const bar = document.querySelector('#navbar')
  if (!bar) return
  const names = { light: 'Light', dark: 'Dark', auto: 'Auto' }
  const glyphs = {
    light: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5"/>',
    dark: '<path d="M20.5 14A9 9 0 0 1 10 3.5 9 9 0 1 0 20.5 14Z"/>',
    auto: '<circle cx="12" cy="12" r="9"/><path fill="currentColor" d="M12 3a9 9 0 0 0 0 18Z"/>'
  }
  function icon(mode) {
    const span = document.createElement('span')
    span.className = 'themakr-mode'
    span.setAttribute('aria-hidden', 'true')
    span.innerHTML = '<svg focusable="false" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' + glyphs[mode] + '</svg>'
    return span
  }
  let toggle = bar.querySelector('#dropdown-lightswitch')
  if (!toggle) {
    const list = document.createElement('ul')
    list.className = 'navbar-nav'
    list.innerHTML = '<li class="nav-item dropdown"><button type="button" class="nav-link dropdown-toggle" id="dropdown-lightswitch" data-bs-toggle="dropdown" aria-expanded="false"></button><ul class="dropdown-menu dropdown-menu-end" aria-labelledby="dropdown-lightswitch"></ul></li>'
    const menu = list.querySelector('.dropdown-menu')
    for (const [mode, label] of Object.entries(names)) {
      const row = document.createElement('li')
      const button = document.createElement('button')
      button.type = 'button'
      button.className = 'dropdown-item'
      button.dataset.bsThemeValue = mode
      button.textContent = label
      row.append(button)
      menu.append(row)
    }
    bar.append(list)
    toggle = list.querySelector('#dropdown-lightswitch')
  }
  for (const button of bar.querySelectorAll('[data-bs-theme-value]')) {
    const mode = button.dataset.bsThemeValue
    if (!Object.hasOwn(names, mode)) continue
    button.replaceChildren(icon(mode), document.createTextNode(button.textContent.trim() || names[mode]))
  }
  function update() {
    const mode = getStoredTheme() || 'auto'
    toggle.replaceChildren(icon(mode))
    toggle.setAttribute('aria-label', 'Colour mode, ' + names[mode])
    toggle.title = 'Colour mode, ' + names[mode]
  }
  update()
  bar.addEventListener('click', event => {
    if (event.target.closest('[data-bs-theme-value]')) update()
  })
  // Keep the explicit selection announced after Bootstrap updates its state.
  window.addEventListener('load', update, { once: true })
})


let themeInMemory = null
const getStoredTheme = () => {
  if (themeInMemory !== null) return themeInMemory
  try {
    const theme = localStorage.getItem('theme')
    return ['light', 'dark', 'auto'].includes(theme) ? theme : 'auto'
  } catch (_) {
    return 'auto'
  }
}
const setStoredTheme = theme => {
  themeInMemory = theme
  try {
    localStorage.setItem('theme', theme)
  } catch (_) {
    // The current page still keeps the explicit selection in memory.
  }
}

const getPreferredTheme = () => {
  const storedTheme = getStoredTheme()
  if (storedTheme) {
    return storedTheme
  }

  return window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'
}

const setTheme = theme => {
  if (theme === 'auto') {
    document.documentElement.setAttribute('data-bs-theme', (window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'))
  } else {
    document.documentElement.setAttribute('data-bs-theme', theme)
  }
}

function bsSetupThemeToggle() {
  'use strict'

  const showActiveTheme = (theme, focus = false) => {
    var activeLabel, activeIcon;

    document.querySelectorAll('[data-bs-theme-value]').forEach(element => {
      const buttonTheme = element.getAttribute('data-bs-theme-value')
      const isActive = buttonTheme == theme

      element.classList.toggle('active', isActive)
      element.setAttribute('aria-pressed', isActive)

      if (isActive) {
        activeLabel = element.textContent;
        activeIcon = element.querySelector('span').classList.value;
      }
    })

    const themeSwitcher = document.querySelector('#dropdown-lightswitch')
    if (!themeSwitcher) {
      return
    }

    themeSwitcher.setAttribute('aria-label', activeLabel)
    themeSwitcher.querySelector('span').classList.value = activeIcon;

    if (focus) {
      themeSwitcher.focus()
    }
  }

  window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => {
    const storedTheme = getStoredTheme()
    if (storedTheme !== 'light' && storedTheme !== 'dark') {
      setTheme(getPreferredTheme())
    }
  })

  window.addEventListener('DOMContentLoaded', () => {
    showActiveTheme(getPreferredTheme())

    document
      .querySelectorAll('[data-bs-theme-value]')
      .forEach(toggle => {
        toggle.addEventListener('click', () => {
          const theme = toggle.getAttribute('data-bs-theme-value')
          setTheme(theme)
          setStoredTheme(theme)
          showActiveTheme(theme, true)
        })
      })
  })
}

setTheme(getPreferredTheme());
bsSetupThemeToggle();
