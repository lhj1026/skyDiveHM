// Only pixels from the current observation may establish a candidate.
export class Label {
  constructor(public text: string, public x: number, public y: number, public h: number) {}
}
export function unique(lines: Label[], text: string): Label | undefined {
  const hits = lines.filter((line: Label) => line.text === text)
  return hits.length === 1 ? hits[0] : undefined
}

export function routeButton(lines: Label[], name: string, saved: boolean): Label | undefined {
  const top = unique(lines, '重置列表')
  const bottom = unique(lines, '验证')
  if (!top || !bottom || bottom.y <= top.y) return undefined
  const rows = lines.filter((line: Label) => line.y > top.y + top.h && line.y < bottom.y - bottom.h)
  const route = unique(rows, name)
  if (!route) return undefined
  const actions = rows.filter((line: Label) => line.x > route.x && line.h > 0 &&
    Math.abs(line.y - route.y) <= 1.65 * route.h &&
    ['+收藏', '收藏', '已收藏'].includes(line.text))
  if (actions.length !== 1 || (actions[0].text === '已收藏') !== saved) return undefined
  return actions[0]
}
