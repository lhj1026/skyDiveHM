import { fileIo as fs } from '@kit.CoreFileKit'
export const SYSTEM_BUILD: boolean = true
export const SETTINGS: string = 'com.huawei.hmos.settings'
export const LABELS: string[] = ['蓝牙', '显示和亮度', '声音和振动']

// UI and extension may be in different processes. No node text or screenshots are persisted.
export function writeFile(path: string, data: string): void {
  const f = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC)
  try { fs.writeSync(f.fd, data) } finally { fs.closeSync(f) }
}
export function readFile(path: string): string {
  try { return fs.readTextSync(path) } catch (_) { return '' }
}
export function selectPhoneTask(dir: string, label: string): string {
  const index = LABELS.indexOf(label)
  if (index < 0) throw new Error('未知任务')
  writeFile(dir + '/sky-result', '')
  writeFile(dir + '/sky-task', Date.now() + ':' + index)
  return '等待设置首页 · ' + label
}
export function readPhoneStatus(dir: string): string {
  return readFile(dir + '/sky-result')
}
export function cancelPhoneTask(dir: string): void {
  if (readFile(dir + '/sky-task')) writeFile(dir + '/sky-task', '')
}

export function armTask(dir: string, bundle: string, label: string, proof: string, via: string = ''): string {
  if (!/^[a-zA-Z][\w]*(\.[\w]+)+$/.test(bundle) || bundle.length > 128 ||
    bundle === 'com.example.skydivehm' || !label || !proof || label === proof ||
    via.length > 48 || via === label || via === proof || label.length > 48 || proof.length > 48 || /[:\r\n]/.test(label + proof + via)) return '请核对包名、入口和新页面文字'
  if (/支付|转账|提交|删除|授权|允许|发送|购买|确认|同意|注销|登录|密码|验证码|安装|pay|buy|send|delete|confirm|allow/i.test(label + via)) {
    return '仅供页面导航，请手动执行敏感操作'
  }
  writeFile(dir + '/sky-result', '')
  writeFile(dir + '/sky-task', Date.now() + ':3:' + bundle + ':' + label + ':' + proof + (via ? ':' + via : ''))
  return '已就绪，请在 15 秒内切换到 ' + bundle
}

