/// Downloads [text] as a browser file save (FEAT-03). Returns false when
/// the platform has no download affordance, so callers keep their inline
/// fallback.
bool downloadTextFile(
  String filename,
  String text, {
  String mime = 'text/plain',
}) => false;

/// Opens [html] in a new browser tab with the browser's print dialog. Returns
/// false when unavailable.
bool openPrintPage(String html) => false;
