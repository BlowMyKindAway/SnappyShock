const { contextBridge, ipcRenderer, webUtils } = require('electron');

const eventListeners = new Map();

const readArgValue = (name) => {
  const prefix = `${name}=`;
  const entry = process.argv.find((value) => typeof value === 'string' && value.startsWith(prefix));
  if (!entry) {
    return '';
  }
  return entry.slice(prefix.length);
};

const localOrigin = readArgValue('--snapyshock-local-origin');
const devUiOrigin = readArgValue('--snapyshock-dev-ui-origin');
const apiBaseUrl = readArgValue('--snapyshock-api-base-url');
const clientToken = readArgValue('--snapyshock-client-token');
const runtimeHeadersRaw = readArgValue('--snapyshock-runtime-headers');
const homeDirectory = readArgValue('--snapyshock-home');
const macosMajorRaw = readArgValue('--snapyshock-macos-major');
const macosMajor = Number.parseInt(macosMajorRaw, 10);
const trayEnabled = process.platform !== 'darwin' || readArgValue('--snapyshock-tray-enabled') !== '0';
const nativeFrame = readArgValue('--snapyshock-native-frame') === '1';

const currentOrigin = (() => {
  try {
    return typeof location !== 'undefined' ? location.origin : '';
  } catch {
    return '';
  }
})();
const isLocalPage = currentOrigin !== 'null'
  && (currentOrigin === 'snapyshock-ui://app'
  || (localOrigin && currentOrigin === localOrigin)
  || (devUiOrigin && currentOrigin === devUiOrigin));

if (localOrigin) {
  contextBridge.exposeInMainWorld('__SNAPYSHOCK_LOCAL_ORIGIN__', localOrigin);
}

if (apiBaseUrl) {
  contextBridge.exposeInMainWorld('__SNAPYSHOCK_API_BASE_URL__', apiBaseUrl);
}

if (clientToken && isLocalPage) {
  contextBridge.exposeInMainWorld('__SNAPYSHOCK_CLIENT_TOKEN__', clientToken);
}

if (currentOrigin === 'snapyshock-ui://app') {
  contextBridge.exposeInMainWorld('__SNAPYSHOCK_READ_RUNTIME_CONFIG__', () => ipcRenderer.sendSync('snapyshock:read-runtime-config'));
  contextBridge.exposeInMainWorld('__SNAPYSHOCK_TAKE_BOOT_SESSION_STATUS__', () => ipcRenderer.sendSync('snapyshock:take-boot-session-status'));
  contextBridge.exposeInMainWorld('__SNAPYSHOCK_STARTUP_CONTENT_READY__', () => ipcRenderer.send('snapyshock:startup-content-ready'));
}

const relayHostId = readArgValue('--snapyshock-relay-host-id');
const runtimeKey = readArgValue('--snapyshock-runtime-key');
if (runtimeKey) contextBridge.exposeInMainWorld('__SNAPYSHOCK_RUNTIME_KEY__', runtimeKey);
if (relayHostId && isLocalPage) {
  contextBridge.exposeInMainWorld('__SNAPYSHOCK_RELAY_HOST_ID__', relayHostId);
}

if (readArgValue('--snapyshock-explicit-runtime') === '1') {
  contextBridge.exposeInMainWorld('__SNAPYSHOCK_EXPLICIT_RUNTIME__', true);
}

if (runtimeHeadersRaw && isLocalPage) {
  try {
    const runtimeHeaders = JSON.parse(runtimeHeadersRaw);
    if (runtimeHeaders && typeof runtimeHeaders === 'object' && Object.keys(runtimeHeaders).length > 0) {
      contextBridge.exposeInMainWorld('__SNAPYSHOCK_RUNTIME_HEADERS__', runtimeHeaders);
    }
  } catch {
  }
}

if (isLocalPage && homeDirectory) {
  contextBridge.exposeInMainWorld('__SNAPYSHOCK_HOME__', homeDirectory);
}

if (Number.isFinite(macosMajor) && macosMajor > 0) {
  contextBridge.exposeInMainWorld('__SNAPYSHOCK_MACOS_MAJOR__', macosMajor);
}

contextBridge.exposeInMainWorld('__SNAPYSHOCK_ELECTRON__', {
  runtime: 'electron',
  arch: process.arch,
  trayEnabled,
  nativeFrame,
});

contextBridge.exposeInMainWorld('__SNAPYSHOCK_PLATFORM__', process.platform);

const isStartupSplash = (() => {
  try {
    return location.protocol === 'data:' || location.pathname === '/__splash';
  } catch {
    return false;
  }
})();
if (!isStartupSplash && ipcRenderer.sendSync('snapyshock:take-safe-start') === true) {
  contextBridge.exposeInMainWorld('__SNAPYSHOCK_SAFE_START__', true);
}


const addListener = (event, handler) => {
  const listeners = eventListeners.get(event) || new Set();
  listeners.add(handler);
  eventListeners.set(event, listeners);

  return () => {
    const current = eventListeners.get(event);
    if (!current) {
      return;
    }
    current.delete(handler);
    if (current.size === 0) {
      eventListeners.delete(event);
    }
  };
};

const dispatchNativeEvent = (event, detail) => {
  const listeners = eventListeners.get(event);
  if (listeners) {
    for (const listener of listeners) {
      try {
        listener({ payload: detail });
      } catch (error) {
        console.error(`[electron:preload] listener failed for ${event}:`, error);
      }
    }
  }

  try {
    const domEvent = detail === undefined
      ? new Event(event)
      : new CustomEvent(event, { detail });
    window.dispatchEvent(domEvent);
  } catch (error) {
    console.error(`[electron:preload] failed to dispatch DOM event ${event}:`, error);
  }
};

ipcRenderer.on('snapyshock:emit', (_evt, payload) => {
  if (!payload || typeof payload !== 'object') {
    return;
  }

  const event = typeof payload.event === 'string' ? payload.event : '';
  if (!event) {
    return;
  }

  dispatchNativeEvent(event, payload.detail);
});

const relayDevTunnelPorts = new Map();
let relayDevTunnelHandler = null;
ipcRenderer.on('snapyshock:relay-dev-tunnel-connect', (event, payload) => {
  if (!isLocalPage || !payload || typeof payload.connectionId !== 'string' || !event.ports?.[0]) return;
  const port = event.ports[0];
  relayDevTunnelPorts.set(payload.connectionId, port);
  const spaceId = payload.spaceId ?? null;
  port.onmessage = (messageEvent) => relayDevTunnelHandler?.({
    connectionId: payload.connectionId,
    remotePort: payload.remotePort,
    spaceId,
    message: messageEvent.data,
  });
  port.start();
  relayDevTunnelHandler?.({ connectionId: payload.connectionId, remotePort: payload.remotePort, spaceId, message: { type: 'connect' } });
});

const desktopBridge = {
  invoke: (cmd, args) => ipcRenderer.invoke('snapyshock:invoke', cmd, args || {}),
  openDialog: (options) => ipcRenderer.invoke('snapyshock:dialog:open', options || {}),
  grantFileAccess: (filePath) => ipcRenderer.invoke('snapyshock:file:grant-existing', filePath),
  listen: async (event, handler) => addListener(event, handler),
  pathForFile: (file) => webUtils.getPathForFile(file),
};

if (isLocalPage) {
  desktopBridge.openExternal = (url) => ipcRenderer.invoke('snapyshock:invoke', 'desktop_open_external_url', { url });
  desktopBridge.pickThemeFile = () => ipcRenderer.invoke('snapyshock:invoke', 'desktop_pick_theme_file', {});
  if (process.platform === 'linux') {
    desktopBridge.clipboard = {
      readSelection: () => ipcRenderer.invoke('snapyshock:invoke', 'desktop_clipboard_read_selection', {}),
      writeSelection: (text) => ipcRenderer.invoke('snapyshock:invoke', 'desktop_clipboard_write_selection', { text }),
    };
  }
  desktopBridge.relayDevTunnelListen = (handler) => {
    relayDevTunnelHandler = typeof handler === 'function' ? handler : null;
  };
  desktopBridge.relayDevTunnelPost = (connectionId, message) => {
    relayDevTunnelPorts.get(connectionId)?.postMessage(message);
    if (message?.type === 'close') relayDevTunnelPorts.delete(connectionId);
  };
}

contextBridge.exposeInMainWorld('__SNAPYSHOCK_DESKTOP__', desktopBridge);
