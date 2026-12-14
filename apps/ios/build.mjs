import { build } from 'vite';
import { readFile, writeFile, rm, copyFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const outDir = fileURLToPath(new URL('./Web/', import.meta.url));
// Always use the app's local bridge. Never import deployment or developer .env files.
await build({
  root, envFile: false, envPrefix: 'POSMML_UNUSED_',
  define: {
    'import.meta.env.VITE_API_URL': JSON.stringify('/api'),
    'import.meta.env.VITE_ATTENDANCE_PREVIEW': 'false',
  },
  build: { outDir, emptyOutDir: true, target: 'safari16.4' },
  plugins: [{
    name: 'ios-local-fonts',
    enforce: 'pre',
    async load(id) {
      if (id.endsWith('/src/index.css')) {
        const css = await readFile(id, 'utf8');
        return css.replace(/^@import .*fonts\.googleapis\.com.*$/m, '');
      }
    },
  }],
});
await rm(outDir + 'manual.html', { force: true });
await copyFile(new URL('./startup.js', import.meta.url), outDir + 'assets/startup.js');
const html = await readFile(outDir + 'index.html', 'utf8');
const policy = "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; font-src 'self'; img-src 'self' data: blob: https:; base-uri 'none'; form-action 'none'";
await writeFile(outDir + 'index.html', html.replace('<head>', `<head>\n    <meta http-equiv="Content-Security-Policy" content="${policy}">\n    <script src="/assets/startup.js"></script>`));
