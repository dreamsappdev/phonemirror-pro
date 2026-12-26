const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('pm', {
  onSetup: (cb) => ipcRenderer.on('setup', (e, d) => cb(d)),
  onStatus: (cb) => ipcRenderer.on('status', (e, d) => cb(d)),
  onQR: (cb) => ipcRenderer.on('qr', (e, d) => cb(d)),
  retrySetup: () => ipcRenderer.invoke('retry-setup'),
  refresh: () => ipcRenderer.invoke('refresh'),
  action: (a, s) => ipcRenderer.invoke('action', a, s),
  stop: (s) => ipcRenderer.invoke('stop', s),
  screenshot: (s) => ipcRenderer.invoke('screenshot', s),
  openFolder: (w) => ipcRenderer.invoke('open-folder', w),
  openDeveloper: () => ipcRenderer.invoke('open-developer'),
  connect: (addr) => ipcRenderer.invoke('connect', addr),
  pairCode: (a, c, conn) => ipcRenderer.invoke('pair-code', a, c, conn),
  pairQRStart: () => ipcRenderer.invoke('pair-qr-start'),
  pairQRCancel: () => ipcRenderer.invoke('pair-qr-cancel')
});
