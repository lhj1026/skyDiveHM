export const SYSTEM_BUILD: boolean = false
export function selectPhoneTask(dir: string, label: string): string {
  return '需要系统签名与无障碍扩展，当前为公开版'
}
export function readPhoneStatus(dir: string): string { return '' }
export function cancelPhoneTask(dir: string): void {}
export function armTask(dir: string, bundle: string, label: string, proof: string, via: string = ''): string {
  return '当前安装包未包含系统扩展'
}

