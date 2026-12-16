export const touch: (windowId: number, action: number, x: number, y: number) => number;
export const startVideo: () => number;
export const videoStat: () => number[];
export const stopVideo: () => number;
export const sameScene: (before: ArrayBuffer, fresh: ArrayBuffer) => boolean;
