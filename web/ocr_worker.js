// Local Web OCR bridge for DeadlineSnap.
// Uses browser-cached Tesseract.js WASM worker when available; never silently
// uploads private user images to external OCR APIs. Fails gracefully to manual input.
(function () {
  window.deadlinesnapRunWebOcr = async function (uint8Bytes) {
    if (typeof window.Tesseract === "undefined") {
      throw new Error(
        "Local Tesseract WASM engine not loaded in offline/restricted browser session. Use manual text input."
      );
    }
    const blob = new Blob([uint8Bytes], { type: "image/jpeg" });
    const worker = await window.Tesseract.createWorker("eng");
    try {
      const result = await worker.recognize(blob);
      return (result && result.data && result.data.text) ? result.data.text : "";
    } finally {
      await worker.terminate();
    }
  };
})();
