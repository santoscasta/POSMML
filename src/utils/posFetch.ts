type NativeResponse = { status: number; body: string; headers: Record<string, string> };
type NativeAPI = { postMessage: (request: unknown) => Promise<NativeResponse> };

export function nativeAPI() {
  return (window as Window & { webkit?: { messageHandlers?: { posAPI?: NativeAPI } } })
    .webkit?.messageHandlers?.posAPI;
}

function encodeFile(file: Blob) {
  return new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error('No se pudo leer la imagen.'));
    reader.onload = () => resolve(String(reader.result).split(',')[1]);
    reader.readAsDataURL(file);
  });
}

// Keep the existing Response contract, including 401, operation IDs and diagnostic headers.
export async function posFetch(path: string, options: RequestInit = {}): Promise<Response> {
  const api = nativeAPI();
  if (!api) return fetch(path, options);
  const { body, method = 'GET', signal } = options;
  signal?.throwIfAborted();
  const headers = Object.fromEntries(new Headers(options.headers));
  const content = typeof body === 'string' ? { text: body }
    : body instanceof Blob ? { base64: await encodeFile(body) } : {};
  const request = api.postMessage({ path, method, headers, ...content });
  let cancel: (() => void) | undefined;
  try {
    const result = await (signal ? Promise.race([request, new Promise<never>((_, reject) => {
      cancel = () => reject(signal.reason);
      signal.addEventListener('abort', cancel, { once: true });
      if (signal.aborted) cancel();
    })]) : request);
    return new Response(result.status === 204 ? null : result.body, { status: result.status, headers: result.headers });
  } finally {
    if (cancel) signal?.removeEventListener('abort', cancel);
  }
}
