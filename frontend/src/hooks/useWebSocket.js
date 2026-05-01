import { useEffect, useRef, useCallback, useState } from 'react';

const WS_URL     = process.env.REACT_APP_WS_URL;
const PING_EVERY = 30000; // 30s keep-alive

export function useWebSocket({ username, room, onMessage, onStatusChange }) {
  const ws        = useRef(null);
  const pingTimer = useRef(null);
  const reconnect = useRef(null);
  const attempts  = useRef(0);
  const [status, setStatus] = useState('disconnected'); // connecting | connected | disconnected | error

  const updateStatus = useCallback((s) => {
    setStatus(s);
    onStatusChange?.(s);
  }, [onStatusChange]);

  const connect = useCallback(() => {
    if (!WS_URL || !username) return;
    if (ws.current?.readyState === WebSocket.OPEN) return;

    updateStatus('connecting');
    const url = `${WS_URL}?username=${encodeURIComponent(username)}&room=${encodeURIComponent(room)}`;
    const socket = new WebSocket(url);
    ws.current = socket;

    socket.onopen = () => {
      attempts.current = 0;
      updateStatus('connected');
      // Keep-alive pings
      pingTimer.current = setInterval(() => {
        if (socket.readyState === WebSocket.OPEN) {
          socket.send(JSON.stringify({ type: 'ping' }));
        }
      }, PING_EVERY);
    };

    socket.onmessage = (evt) => {
      try {
        const data = JSON.parse(evt.data);
        if (data.type !== 'pong') onMessage?.(data);
      } catch (e) {
        console.warn('[WS] bad JSON', evt.data);
      }
    };

    socket.onerror = (err) => {
      console.error('[WS] error', err);
      updateStatus('error');
    };

    socket.onclose = () => {
      clearInterval(pingTimer.current);
      updateStatus('disconnected');
      // Exponential backoff reconnect
      const delay = Math.min(1000 * 2 ** attempts.current, 30000);
      attempts.current++;
      reconnect.current = setTimeout(connect, delay);
    };
  }, [username, room, onMessage, updateStatus]);

  useEffect(() => {
    connect();
    return () => {
      clearInterval(pingTimer.current);
      clearTimeout(reconnect.current);
      ws.current?.close();
    };
  }, [connect]);

  const send = useCallback((type, payload = {}) => {
    if (ws.current?.readyState === WebSocket.OPEN) {
      ws.current.send(JSON.stringify({ type, ...payload }));
      return true;
    }
    return false;
  }, []);

  return { status, send };
}
