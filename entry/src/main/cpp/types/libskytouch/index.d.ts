export const touch: (windowId: number, action: number, x: number, y: number) => number;
export const startVideo: (onUpdate: (state: number[]) => void, regionEvents?: boolean) => number;
export const stopVideo: () => number;
export const sameScene: (before: ArrayBuffer, fresh: ArrayBuffer) => boolean;
