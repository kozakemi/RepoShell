(() => {
  'use strict'

  const root = document.documentElement
  const themeButton = document.getElementById('theme-toggle')
  const metaTheme = document.querySelector('meta[name="theme-color"]')

  const theme = () => (root.dataset.theme === 'light' ? 'light' : 'dark')

  function applyTheme(next) {
    root.dataset.theme = next
    window.reposhellRefreshA11y?.()
    if (metaTheme) metaTheme.setAttribute('content', next === 'light' ? '#eef4f5' : '#061a1d')
    try {
      localStorage.setItem('reposhell-theme', next)
    } catch (error) {
      /* storage can be unavailable; the page still works */
    }
  }

  if (themeButton) {
    applyTheme(theme())
    themeButton.addEventListener('click', () => {
      applyTheme(theme() === 'light' ? 'dark' : 'light')
    })
  }

  // Mobile navigation
  const menuButton = document.getElementById('menu-toggle')
  const navLinks = document.getElementById('nav-links')

  function setMenu(open) {
    if (!menuButton || !navLinks) return
    navLinks.classList.toggle('open', open)
    menuButton.setAttribute('aria-expanded', String(open))
    menuButton.setAttribute('aria-label', open ? 'Close navigation' : 'Open navigation')
    window.reposhellRefreshA11y?.()
  }

  if (menuButton && navLinks) {
    menuButton.addEventListener('click', () => setMenu(!navLinks.classList.contains('open')))
    navLinks.addEventListener('click', (event) => {
      if (event.target.closest('a')) setMenu(false)
    })
    document.addEventListener('click', (event) => {
      if (!navLinks.classList.contains('open')) return
      if (!event.target.closest('#nav-links') && !event.target.closest('#menu-toggle')) setMenu(false)
    })
    document.addEventListener('keydown', (event) => {
      if (event.key === 'Escape') setMenu(false)
    })
  }

  // Sticky header edge
  const header = document.querySelector('.site-header')
  if (header) {
    const sync = () => header.classList.toggle('scrolled', window.scrollY > 8)
    sync()
    window.addEventListener('scroll', sync, { passive: true })
  }

  // Copy buttons
  document.querySelectorAll('.copy').forEach((button) => {
    button.addEventListener('click', async () => {
      const value = button.getAttribute('data-copy') || ''
      if (!value) return
      let copied = false
      try {
        await navigator.clipboard.writeText(value)
        copied = true
      } catch (error) {
        const field = document.createElement('textarea')
        field.value = value
        field.setAttribute('readonly', '')
        field.style.position = 'fixed'
        field.style.opacity = '0'
        document.body.appendChild(field)
        field.select()
        copied = document.execCommand('copy')
        field.remove()
      }
      if (!copied) return
      button.classList.add('done')
      const previous = button.getAttribute('aria-label')
      button.setAttribute('aria-label', 'Copied')
      window.setTimeout(() => {
        button.classList.remove('done')
        if (previous) button.setAttribute('aria-label', previous)
      }, 1600)
    })
  })

  // Derive the repository URL when served from GitHub Pages, so the page never
  // hardcodes an owner or repository that may move.
  const host = window.location.hostname
  if (host.endsWith('.github.io')) {
    const owner = host.slice(0, -'.github.io'.length)
    const repo = window.location.pathname.split('/').filter(Boolean)[0]
    const url = repo ? `https://github.com/${owner}/${repo}` : `https://github.com/${owner}`
    document.querySelectorAll('[data-github]').forEach((link) => {
      link.href = url
      link.hidden = false
      link.setAttribute('rel', 'noopener')
    })
  }

  const year = document.getElementById('year')
  if (year) year.textContent = String(new Date().getFullYear())
})()
