# WebFwnc.Gormzz
🌍 Earth Code Globe
An interactive 3D web application that renders Earth in a code/terminal aesthetic using pure HTML, CSS, and JavaScript—with zero external libraries or servers required (Zero-CDN / Offline-ready).
✨ Key Features
￼ Interactive 3D Canvas Globe: Auto-rotates with drag-to-rotate controls and a ⁠Pause⁠ / ⁠Play⁠ toggle.
￼ Clear Water vs. Land Distinction:
￼ Deep-blue ocean sphere with cyan binary digits (⁠0⁠ and ⁠1⁠).
￼ Crisp green country borders and coastlines with no solid interior fill or green land dots.
￼ Sand Dissolve & Reassembly Effect: Smooth 4.5-second cycle (⁠4500ms⁠) where the globe disperses into drifting sand particles and reforms.
￼ Settings Panel & 2D Interactive Map (⁠⚙ الإعدادات⁠):
￼ Interactive 3D spherical globe map with graticule lines, drag-to-rotate, wheel zoom (⁠1x⁠ – ⁠5x⁠), and hover/click country selection.
￼ Instant country search by English name.
￼ Clicking any country (on the main 3D globe or the 3D Settings globe) rotates both globes to it and highlights its borders in white.
🗂️ Repository Structure
￼ ⁠index.html⁠: Page markup and layout.
￼ ⁠style.css⁠: Terminal theme, HUD, and RTL Settings panel styles.
￼ ⁠app.js⁠: 3D projection engine, sand-dissolve animation, TopoJSON decoder, and 3D Settings globe.
￼ ⁠world-atlas-data.js⁠: Embedded TopoJSON world map data (⁠Natural Earth 110m⁠).
￼ ⁠README.md⁠: Project documentation.
￼ ⁠LICENSE⁠: MIT License & Patent / Intellectual Property Notice.
🚀 Deploying on GitHub Pages
1. Upload all files (⁠index.html⁠, ⁠style.css⁠, ⁠app.js⁠, ⁠world-atlas-data.js⁠, ⁠README.md⁠, ⁠LICENSE⁠) to your GitHub repository.
2. Open Settings → Pages and choose the ⁠main⁠ branch to publish.
📜 License & Intellectual Property
Licensed under the terms in LICENSE. All forks and derivatives must retain the copyright and patent attribution notice.
