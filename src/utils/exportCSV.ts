export function exportCSV(name: string, text: string) {
  const csv = (window as Window & {
    webkit?: { messageHandlers?: { posCSV?: { postMessage(input: { name: string; text: string }): Promise<boolean> } } };
  }).webkit?.messageHandlers?.posCSV;
  if (csv) {
    void csv.postMessage({ name, text }).catch(() => false).then(shared => {
      if (!shared) window.alert('No se pudo compartir el archivo CSV. Inténtalo de nuevo.');
    });
    return;
  }
  const link = document.createElement('a');
  const url = URL.createObjectURL(new Blob([text], { type: 'text/csv;charset=utf-8' }));
  link.href = url;
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
