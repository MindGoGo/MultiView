// 更新打包用的廣告與追蹤器清單（R17、R180）：下載最新的 EasyList、EasyPrivacy 到 resources/。
// 程式執行時不下載清單；更新後要重新打包（npm run dist）才會生效。
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const dir = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'resources')
fs.mkdirSync(dir, { recursive: true })
for (const name of ['easylist.txt', 'easyprivacy.txt']) {
  const res = await fetch(`https://easylist.to/easylist/${name}`)
  if (!res.ok) throw new Error(`${name} 下載失敗：${res.status} ${res.statusText}`)
  const text = await res.text()
  if (!text.startsWith('[Adblock Plus')) throw new Error(`${name} 下載的內容不是廣告清單`)
  fs.writeFileSync(path.join(dir, name), text)
  console.log(`已更新 ${name}（版本 ${/^! Version: (\S+)/m.exec(text)?.[1] ?? '未知'}）`)
}
