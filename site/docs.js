// Copies an example or a whole page. Without scripts, the buttons are not there.
const ready = (b, text) => {
  const name = b.getAttribute('aria-label')
  b.hidden = false
  b.onclick = () => navigator.clipboard.writeText(text()).then(() => 'Copied', () => 'Not copied').then(word => {
    b.dataset.state = word === 'Copied' ? 'done' : 'failed'
    b.setAttribute('aria-label', word)
    clearTimeout(b.timer)
    b.timer = setTimeout(() => { delete b.dataset.state; b.setAttribute('aria-label', name) }, 1500)
  })
}
for (const m of document.querySelectorAll('.menu')) m.onclick = e => { if (e.target.closest('a[href^="#"]')) m.open = false }
for (const b of document.querySelectorAll('.copy')) ready(b, () => b.nextElementSibling.textContent)
for (const b of document.querySelectorAll('.copy-page')) fetch(b.dataset.from).then(r => r.ok ? r.text() : Promise.reject()).then(t => ready(b, () => t), () => {})
