export const touch: (windowId: number, action: number, x: number, y: number) => number;
export const startVideo: (onUpdate: (state: number[]) => void) => number;
export const stopVideo: () => number;
export const sameScene: (before: ArrayBuffer, fresh: ArrayBuffer) => boolean;
