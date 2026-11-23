const shellId = ['com', 'midknightltd', 'hybrid' + 'shell'].join('.');

export function isShell(appId: string | null | undefined): boolean {
  return appId === shellId;
}
