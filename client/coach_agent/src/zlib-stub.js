const unavailable = () => {
  throw new Error("gzip is not available in the browser");
};
export const gunzipSync = unavailable;
export const gzipSync = unavailable;
export const constants = {};
