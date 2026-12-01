(() => {
  const mascot = document.querySelector('.mascot-hero');
  if (!mascot) return;

  const files = [
    '/assets/ditty-approved-part-0.txt',
    '/assets/ditty-approved-part-1.txt',
    '/assets/ditty-approved-part-2.txt',
    '/assets/ditty-approved-part-3.txt',
    '/assets/ditty-approved-part-4.txt',
    '/assets/ditty-approved-part-5.txt',
    '/assets/ditty-approved-part-6.txt'
  ];

  Promise.all(files.map(async (path) => {
    const response = await fetch(path, { cache: 'force-cache' });
    if (!response.ok) throw new Error('Could not load mascot image data: ' + path);
    return response.text();
  }))
    .then((parts) => {
      const encoded = parts.join('').replace(/\s/g, '');
      const binary = atob(encoded);
      const bytes = new Uint8Array(binary.length);
      for (let i = 0; i < binary.length; i += 1) {
        bytes[i] = binary.charCodeAt(i);
      }

      const imageUrl = URL.createObjectURL(
        new Blob([bytes], { type: 'image/webp' })
      );
      mascot.addEventListener('load', () => URL.revokeObjectURL(imageUrl), { once: true });
      mascot.src = imageUrl;
    })
    .catch((error) => {
      console.error('Could not load the approved Ditty mascot image:', error);
    });
})();
