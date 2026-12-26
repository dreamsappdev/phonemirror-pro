// PhoneMirror Pro by DreamsAppDev - https://dreamsappdev.com
// Windows + Mac, one codebase. First open auto-downloads scrcpy + adb.
const { app, BrowserWindow, ipcMain, shell } = require('electron');
const path = require('path');
const fs = require('fs');
const os = require('os');
const crypto = require('crypto');
const https = require('https');
const { spawn, execFile } = require('child_process');
const QRCode = require('qrcode');

const isWin = process.platform === 'win32';
const isMac = process.platform === 'darwin';
const SCRCPY_VERSION = 'v5.1';

let win = null;
let proc = null;
let lastRecording = null;
let qrTimer = null;

function toolsRoot() {
  return path.join(app.getPath('userData'), 'tools');
}
function findTool(name) {
  const root = toolsRoot();
  const exe = isWin ? name + '.exe' : name;
  const stack = [root];
  while (stack.length) {
    const dir = stack.pop();
    let entries = [];
    try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch { continue; }
    for (const e of entries) {
      const p = path.join(dir, e.name);
      if (e.isFile() && e.name === exe) return p;
      if (e.isDirectory()) stack.push(p);
    }
  }
  return null;
}
function scrcpyPath() { return findTool('scrcpy'); }
function adbPath() { return findTool('adb'); }
function toolsReady() { return !!(scrcpyPath() && adbPath()); }
function recDir() { return path.join(os.homedir(), isWin ? 'Videos' : 'Movies', 'PhoneMirror'); }
function shotDir() { return path.join(os.homedir(), 'Desktop', 'PhoneMirror-Shots'); }

function asset() {
  if (isWin) {
    if (process.arch === 'arm64') return { file: `scrcpy-winarm64-${SCRCPY_VERSION}.zip`, sha: null };
    return { file: `scrcpy-win64-${SCRCPY_VERSION}.zip`, sha: 'c605b06a5875f54dcceecc499dcee0eca0e3102ecfacf738660c12dbcbdc78d4' };
  }
  if (process.arch === 'arm64') return { file: `scrcpy-macos-aarch64-${SCRCPY_VERSION}.tar.gz`, sha: '7b7a3323ab4936bcfee60b4312c58406a8367339f528f5d3a0b871798a8eaa26' };
  return { file: `scrcpy-macos-x86_64-${SCRCPY_VERSION}.tar.gz`, sha: '54a6b3184c72d6fb1a0dda7cb1f38cc6c83ea76f1d8d5ff221fe1a6870a2af93' };
}

function send(channel, data) {
  if (win && !win.isDestroyed()) win.webContents.send(channel, data);
}

function download(url, dest, onProgress) {
  return new Promise((resolve, reject) => {
    https.get(url, (res) => {
      if ([301, 302, 303, 307, 308].includes(res.statusCode) && res.headers.location) {
        res.resume();
        download(res.headers.location, dest, onProgress).then(resolve, reject);
        return;
      }
      if (res.statusCode !== 200) { reject(new Error('HTTP ' + res.statusCode)); return; }
      const total = parseInt(res.headers['content-length'] || '0', 10);
      let got = 0;
      const out = fs.createWriteStream(dest);
      res.on('data', (chunk) => {
        got += chunk.length;
        if (total > 0) onProgress(Math.round(got / total * 100));
      });
      res.pipe(out);
      out.on('finish', () => out.close(() => resolve()));
      out.on('error', reject);
    }).on('error', reject);
  });
}

function runFile(file, args) {
  return new Promise((resolve) => {
    execFile(file, args, { windowsHide: true, maxBuffer: 4 * 1024 * 1024 }, (err, stdout, stderr) => {
      resolve({ ok: !err, out: (stdout || '') + (stderr || '') });
    });
  });
}

async function setupTools() {
  const { file, sha } = asset();
  const url = `https://github.com/Genymobile/scrcpy/releases/download/${SCRCPY_VERSION}/${file}`;
  const tmp = path.join(app.getPath('temp'), file);
  send('setup', { stage: 'download', pct: 0, msg: 'Download shuru ho raha hai...' });
  await download(url, tmp, (pct) => send('setup', { stage: 'download', pct, msg: `Download ho raha hai... ${pct}%` }));
  send('setup', { stage: 'install', pct: 100, msg: 'Download ho gaya. Install ho raha hai...' });
  if (sha) {
    const hash = crypto.createHash('sha256').update(fs.readFileSync(tmp)).digest('hex');
    if (hash !== sha) throw new Error('File ki jaanch fail ho gayi.');
  }
  fs.mkdirSync(toolsRoot(), { recursive: true });
  const tarArgs = isWin ? ['-xf', tmp, '-C', toolsRoot()] : ['xzf', tmp, '-C', toolsRoot(), '--strip-components=1'];
  const r = await runFile(isWin ? 'tar.exe' : '/usr/bin/tar', tarArgs);
  if (!r.ok) throw new Error('Install fail ho gaya. ' + r.out.trim());
  if (isMac) {
    for (const t of [scrcpyPath(), adbPath()]) if (t) fs.chmodSync(t, 0o755);
    await runFile('/usr/bin/xattr', ['-dr', 'com.apple.quarantine', toolsRoot()]);
  }
  if (!toolsReady()) throw new Error('Tools install nahi hue.');
  send('setup', { stage: 'done', pct: 100, msg: 'Setup ho gaya!' });
}

async function refreshDevices() {
  const adb = adbPath();
  if (!adb) return [];
  const { out } = await runFile(adb, ['devices']);
  const devices = [];
  for (const line of out.split(/\r?\n/)) {
    const parts = line.split('\t');
    if (parts.length === 2 && parts[1].trim() === 'device') {
      const serial = parts[0].trim();
      const m = await runFile(adb, ['-s', serial, 'shell', 'getprop', 'ro.product.model']);
      const model = m.out.trim() || 'Phone';
      const idx = devices.findIndex((d) => d.label.startsWith(model));
      if (idx >= 0) {
        if (devices[idx].serial.includes('_adb-tls') && !serial.includes('_adb-tls')) {
          devices[idx] = { label: `${model} (${serial})`, serial };
        }
      } else {
        devices.push({ label: `${model} (${serial})`, serial });
      }
    }
  }
  return devices;
}

function stamp() {
  const d = new Date();
  const p = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}-${p(d.getHours())}${p(d.getMinutes())}${p(d.getSeconds())}`;
}

async function cropArgs(ratio, serial) {
  const { out } = await runFile(adbPath(), ['-s', serial, 'shell', 'wm', 'size']);
  const nums = out.match(/\d+/g) || [];
  if (nums.length < 2) return [];
  const w = parseInt(nums[nums.length - 2], 10);
  const h = parseInt(nums[nums.length - 1], 10);
  let cw = w, ch = h;
  if (ratio === '16:9') { ch = Math.floor(w * 9 / 16); if (ch > h) { ch = h; cw = Math.floor(h * 16 / 9); } }
  else { cw = Math.floor(h * 9 / 16); if (cw > w) { cw = w; ch = Math.floor(w * 16 / 9); } }
  cw -= cw % 2; ch -= ch % 2;
  return [`--crop=${cw}:${ch}:${Math.floor((w - cw) / 2)}:${Math.floor((h - ch) / 2)}`];
}

function recArgs(name) {
  fs.mkdirSync(recDir(), { recursive: true });
  const file = path.join(recDir(), `${name}-${stamp()}.mp4`);
  lastRecording = file;
  return ['--max-size=1920', '--video-bit-rate=16M', '--max-fps=60', `--record=${file}`];
}

function stopProc() {
  return new Promise((resolve) => {
    if (!proc || proc.killed) { proc = null; resolve(); return; }
    const p = proc;
    proc = null;
    let done = false;
    const finish = () => { if (!done) { done = true; resolve(); } };
    p.once('exit', finish);
    try {
      if (isWin) p.kill();
      else p.kill('SIGINT');
    } catch { finish(); return; }
    setTimeout(() => { try { p.kill('SIGKILL'); } catch {} finish(); }, 4000);
  });
}

async function startAction(action, serial) {
  if (!serial) return { ok: false, msg: 'Pehle phone connect karein, phir Refresh dabayein.' };
  await stopProc();
  let extra = [];
  let msg = '';
  lastRecording = null;
  switch (action) {
    case 'battery': extra = ['--turn-screen-off']; msg = 'Battery Save mirror chal raha hai. Phone screen band, computer par control.'; break;
    case 'normal': extra = []; msg = 'Normal mirror chal raha hai.'; break;
    case 'full': extra = ['--turn-screen-off', '--fullscreen']; msg = 'Full screen mirror.'; break;
    case 'yt': extra = ['--turn-screen-off', ...(await cropArgs('16:9', serial)), ...recArgs('youtube')]; msg = 'YouTube 16:9 recording chal rahi hai. Band: STOP dabayein.'; break;
    case 'ytMic': extra = ['--turn-screen-off', ...(await cropArgs('16:9', serial)), '--audio-source=mic', ...recArgs('youtube-mic')]; msg = 'YouTube recording, phone ke mic ki awaz ke saath. Phone paas rakhein.'; break;
    case 'shorts': extra = ['--turn-screen-off', ...(await cropArgs('9:16', serial)), ...recArgs('shorts')]; msg = 'Shorts/Reels 9:16 recording chal rahi hai.'; break;
    case 'shortsMic': extra = ['--turn-screen-off', ...(await cropArgs('9:16', serial)), '--audio-source=mic', ...recArgs('shorts-mic')]; msg = 'Shorts recording, phone ke mic ki awaz ke saath. Phone paas rakhein.'; break;
    case 'tutorial': extra = ['--show-touches', '--audio-source=mic', ...recArgs('tutorial')]; msg = 'Tutorial recording: tap ke nishan nazar aayenge, awaz phone ke mic se.'; break;
    case 'recordOnly': extra = ['--turn-screen-off', '--no-window', ...recArgs('record')]; msg = 'Sirf recording ho rahi hai, window nahi khulegi. Band: STOP.'; break;
    case 'camera': extra = ['--video-source=camera', '--camera-facing=back']; msg = 'Phone ka back camera computer par hai.'; break;
    default: return { ok: false, msg: 'Unknown option.' };
  }
  const p = spawn(scrcpyPath(), ['-s', serial, '--stay-awake', ...extra], { windowsHide: false });
  proc = p;
  p.on('exit', (code) => {
    if (proc === p) {
      proc = null;
      if (code && code !== 0) send('status', 'Mirror band ho gaya ya error aaya. Phone unlock aur Wireless debugging ON check kar ke Refresh dabayein.');
    }
  });
  p.on('error', () => send('status', 'scrcpy nahi chala. App band karke dobara kholein.'));
  return { ok: true, msg };
}

function createWindow() {
  win = new BrowserWindow({
    width: 560, height: 720, resizable: false,
    title: 'PhoneMirror Pro by DreamsAppDev',
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false }
  });
  win.setMenuBarVisibility(false);
  win.loadFile(path.join(__dirname, 'index.html'));
  win.webContents.once('did-finish-load', async () => {
    if (toolsReady()) {
      send('setup', { stage: 'done', pct: 100, msg: '' });
    } else {
      try { await setupTools(); }
      catch (e) { send('setup', { stage: 'error', pct: 0, msg: e.message + ' Internet check karke dobara try karein.' }); }
    }
  });
}

app.whenReady().then(createWindow);
app.on('window-all-closed', async () => { await stopProc(); app.quit(); });

ipcMain.handle('retry-setup', async () => {
  try { await setupTools(); return { ok: true }; }
  catch (e) { send('setup', { stage: 'error', pct: 0, msg: e.message + ' Internet check karke dobara try karein.' }); return { ok: false }; }
});
ipcMain.handle('refresh', () => refreshDevices());
ipcMain.handle('action', (e, action, serial) => startAction(action, serial));
ipcMain.handle('stop', async () => {
  const was = lastRecording;
  await stopProc();
  lastRecording = null;
  if (was) {
    let size = 0;
    try { size = fs.statSync(was).size; } catch {}
    if (size > 0) return { msg: `Recording save ho gayi: ${path.basename(was)} (${(size / 1048576).toFixed(1)} MB). Recordings Kholain dabayein.` };
    return { msg: 'Recording file khaali hai, kuch record nahi hua. Phone unlock kar ke dobara try karein.' };
  }
  return { msg: 'Band kar diya.' };
});
ipcMain.handle('screenshot', async (e, serial) => {
  if (!serial) return { msg: 'Pehle phone connect karein.' };
  fs.mkdirSync(shotDir(), { recursive: true });
  const file = path.join(shotDir(), `shot-${stamp()}.png`);
  const data = await new Promise((resolve) => {
    const p = spawn(adbPath(), ['-s', serial, 'exec-out', 'screencap', '-p'], { windowsHide: true });
    const chunks = [];
    p.stdout.on('data', (c) => chunks.push(c));
    p.on('close', () => resolve(Buffer.concat(chunks)));
    p.on('error', () => resolve(Buffer.alloc(0)));
  });
  if (!data.length) return { msg: 'Screenshot nahi hua. Phone unlock kar ke dobara try karein.' };
  fs.writeFileSync(file, data);
  return { msg: 'Screenshot save ho gaya: Desktop/PhoneMirror-Shots' };
});
ipcMain.handle('open-folder', (e, which) => {
  const dir = which === 'rec' ? recDir() : shotDir();
  fs.mkdirSync(dir, { recursive: true });
  shell.openPath(dir);
});
ipcMain.handle('open-developer', () => shell.openExternal('https://dreamsappdev.com'));
ipcMain.handle('connect', async (e, addr) => {
  const r = await runFile(adbPath(), ['connect', addr]);
  return { ok: r.out.includes('connected'), msg: r.out.trim() };
});
ipcMain.handle('pair-code', async (e, pairAddr, code, connectAddr) => {
  const r = await runFile(adbPath(), ['pair', pairAddr, code]);
  if (!r.out.includes('Successfully paired')) return { ok: false, msg: 'Pair nahi hua: ' + r.out.trim() };
  if (!connectAddr) return { ok: true, pairedOnly: true, msg: 'Pair ho gaya. Ab Connect IP:port dabaa kar connect wala IP:port likhein.' };
  const c = await runFile(adbPath(), ['connect', connectAddr]);
  return { ok: c.out.includes('connected'), msg: c.out.includes('connected') ? 'Pair aur connect ho gaya.' : 'Pair ho gaya, connect nahi hua: ' + c.out.trim() };
});
ipcMain.handle('pair-qr-start', async () => {
  const svc = 'adb-' + crypto.randomBytes(5).toString('hex');
  const pass = crypto.randomBytes(6).toString('hex');
  const text = `WIFI:T:ADB;S:${svc};P:${pass};;`;
  const dataUrl = await QRCode.toDataURL(text, { width: 320, margin: 2 });
  const tried = new Set();
  let tries = 0;
  clearInterval(qrTimer);
  qrTimer = setInterval(async () => {
    tries += 1;
    if (tries > 45) {
      clearInterval(qrTimer);
      send('qr', { stage: 'error', msg: 'QR se phone nahi mila. Dono aik hi WiFi par hon aur QR scan ho gaya ho. Pair Code Se wala tareeqa try karein.' });
      return;
    }
    const { out } = await runFile(adbPath(), ['mdns', 'services']);
    const addrs = [];
    for (const line of out.split(/\r?\n/)) {
      if (line.includes('adb-tls-pairing')) {
        const parts = line.trim().split(/\s+/);
        const addr = parts[parts.length - 1];
        if (line.includes(svc)) addrs.unshift(addr); else addrs.push(addr);
      }
    }
    for (const addr of addrs) {
      if (tried.has(addr)) continue;
      tried.add(addr);
      const r = await runFile(adbPath(), ['pair', addr, pass]);
      if (r.out.includes('Successfully paired')) {
        clearInterval(qrTimer);
        // Khud connect try karein
        const m = await runFile(adbPath(), ['mdns', 'services']);
        for (const line of m.out.split(/\r?\n/)) {
          if (line.includes('adb-tls-connect')) {
            const parts = line.trim().split(/\s+/);
            await runFile(adbPath(), ['connect', parts[parts.length - 1]]);
          }
        }
        const devices = await refreshDevices();
        send('qr', { stage: 'done', devices, msg: devices.length ? 'QR se pair aur connect ho gaya.' : 'QR se pair ho gaya. Ab Connect IP:port se main screen wala IP:port likhein.' });
        return;
      }
    }
  }, 2000);
  return { dataUrl };
});
ipcMain.handle('pair-qr-cancel', () => { clearInterval(qrTimer); });
