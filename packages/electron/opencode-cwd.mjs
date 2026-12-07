export const resolveManagedOpenCodeCwd = ({ env, homedir }) => {
  const configured = typeof env?.SNAPYSHOCK_OPENCODE_CWD === 'string'
    ? env.SNAPYSHOCK_OPENCODE_CWD.trim()
    : '';
  if (configured) {
    return configured;
  }

  const home = typeof homedir === 'function' ? homedir() : '';
  return typeof home === 'string' && home.trim() ? home : process.cwd();
};
