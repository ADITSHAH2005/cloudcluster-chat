const API_URL = process.env.REACT_APP_API_URL;

export async function fetchHistory(room, limit = 50) {
  if (!API_URL) return [];
  try {
    const res = await fetch(`${API_URL}/history?room=${encodeURIComponent(room)}&limit=${limit}`);
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const data = await res.json();
    return data.messages || [];
  } catch (e) {
    console.error('[API] fetchHistory failed:', e);
    return [];
  }
}
