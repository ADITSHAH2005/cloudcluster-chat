import React, { useState, useEffect, useRef, useCallback } from 'react';
import { useWebSocket } from '../hooks/useWebSocket';
import { fetchHistory } from '../utils/api';
import MessageBubble from './MessageBubble';
import './ChatScreen.css';

const AVATARS = ['◆','▲','●','■','★','◉','▼','◗'];
const COLORS  = ['#4ade80','#60a5fa','#a78bfa','#fbbf24','#f87171','#22d3ee','#fb923c','#f472b6'];

function userColor(name) {
  let h = 0;
  for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) & 0xffffffff;
  return COLORS[Math.abs(h) % COLORS.length];
}
function userAvatar(name) {
  let h = 0;
  for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) & 0xffffffff;
  return AVATARS[Math.abs(h) % AVATARS.length];
}

export default function ChatScreen({ session, onLeave }) {
  const { username, room } = session;
  const [messages,  setMessages]  = useState([]);
  const [input,     setInput]     = useState('');
  const [typing,    setTyping]    = useState({}); // { username: timestamp }
  const [wsStatus,  setWsStatus]  = useState('connecting');
  const [histLoaded,setHistLoaded]= useState(false);

  const bottomRef   = useRef(null);
  const typingTimer = useRef(null);
  const inputRef    = useRef(null);

  // Load history on mount
  useEffect(() => {
    fetchHistory(room).then(hist => {
      setMessages(hist.map(m => ({ ...m, _hist: true })));
      setHistLoaded(true);
    });
  }, [room]);

  // Handle incoming WS messages
  const handleMessage = useCallback((msg) => {
    if (msg.type === 'message') {
      setMessages(prev => {
        // Avoid duplicates (sender already has it locally)
        if (prev.find(m => m.messageId === msg.messageId)) return prev;
        return [...prev, msg];
      });
      // Clear typing indicator for this user
      setTyping(prev => { const n = { ...prev }; delete n[msg.username]; return n; });
    } else if (msg.type === 'typing') {
      if (msg.username !== username) {
        setTyping(prev => ({ ...prev, [msg.username]: Date.now() }));
        // Auto-clear after 3s
        setTimeout(() => {
          setTyping(prev => {
            const n = { ...prev };
            if (Date.now() - (n[msg.username] || 0) >= 2900) delete n[msg.username];
            return n;
          });
        }, 3100);
      }
    } else if (msg.type === 'system') {
      setMessages(prev => [...prev, { ...msg, messageId: `sys-${Date.now()}` }]);
    }
  }, [username]);

  const { status, send } = useWebSocket({
    username, room,
    onMessage: handleMessage,
    onStatusChange: setWsStatus,
  });

  // Auto-scroll
  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: 'smooth' });
  }, [messages]);

  // Send message
  const handleSend = useCallback((e) => {
    e?.preventDefault();
    const content = input.trim();
    if (!content) return;
    if (wsStatus !== 'connected') return;

    const tempId = `local-${Date.now()}`;
    // Optimistic UI — add immediately
    setMessages(prev => [...prev, {
      messageId: tempId,
      username, room, content,
      timestamp: new Date().toISOString(),
      _pending: true,
    }]);
    setInput('');
    clearTimeout(typingTimer.current);

    send('message', { content });
  }, [input, wsStatus, username, room, send]);

  // Typing indicator
  const handleInputChange = (e) => {
    setInput(e.target.value);
    clearTimeout(typingTimer.current);
    if (e.target.value) {
      send('typing');
      typingTimer.current = setTimeout(() => {}, 2000);
    }
  };

  // Keyboard shortcut
  const handleKeyDown = (e) => {
    if (e.key === 'Enter' && !e.shiftKey) {
      e.preventDefault();
      handleSend();
    }
  };

  const typingUsers = Object.keys(typing);
  const isConnected = wsStatus === 'connected';

  return (
    <div className="chat">
      {/* ── Header ── */}
      <header className="chat__header">
        <div className="chat__header-left">
          <div className="chat__logo">⛨</div>
          <div>
            <div className="chat__room-name">#{room}</div>
            <div className="chat__room-sub">CloudCluster Chat</div>
          </div>
        </div>

        <div className="chat__header-center">
          <div className={`status-pill status-pill--${wsStatus}`}>
            <div className="status-pill__dot" />
            {wsStatus === 'connected'    ? 'Connected to AWS' :
             wsStatus === 'connecting'   ? 'Connecting...'    :
             wsStatus === 'error'        ? 'Connection error' : 'Reconnecting...'}
          </div>
        </div>

        <div className="chat__header-right">
          <div className="aws-info">
            <span className="aws-info__label">API Gateway WebSocket</span>
            <span className="aws-info__sep">·</span>
            <span className="aws-info__label">Lambda</span>
            <span className="aws-info__sep">·</span>
            <span className="aws-info__label">DynamoDB</span>
          </div>
          <button className="leave-btn" onClick={onLeave}>Leave</button>
        </div>
      </header>

      {/* ── Messages ── */}
      <div className="chat__messages">
        {!histLoaded && (
          <div className="chat__loading">
            <div className="loading-dots"><span/><span/><span/></div>
            Loading history from DynamoDB...
          </div>
        )}

        {histLoaded && messages.length === 0 && (
          <div className="chat__empty">
            <div className="chat__empty-icon">◈</div>
            <div className="chat__empty-text">No messages yet</div>
            <div className="chat__empty-sub">Be the first to say something in #{room}</div>
          </div>
        )}

        {messages.map((msg, i) => (
          <MessageBubble
            key={msg.messageId}
            msg={msg}
            isSelf={msg.username === username}
            color={userColor(msg.username)}
            avatar={userAvatar(msg.username)}
            prevMsg={messages[i - 1]}
          />
        ))}

        {/* Typing indicator */}
        {typingUsers.length > 0 && (
          <div className="typing-indicator">
            <div className="typing-bubbles"><span/><span/><span/></div>
            <span>
              {typingUsers.join(', ')} {typingUsers.length === 1 ? 'is' : 'are'} typing...
            </span>
          </div>
        )}

        <div ref={bottomRef} />
      </div>

      {/* ── Input bar ── */}
      <div className="chat__input-bar">
        <div className={`chat__input-wrap ${!isConnected ? 'chat__input-wrap--disabled' : ''}`}>
          <div className="chat__self-avatar" style={{ color: userColor(username) }}>
            {userAvatar(username)}
          </div>
          <textarea
            ref={inputRef}
            className="chat__textarea"
            placeholder={isConnected ? `Message #${room}...` : 'Connecting to AWS...'}
            value={input}
            onChange={handleInputChange}
            onKeyDown={handleKeyDown}
            disabled={!isConnected}
            rows={1}
          />
          <button
            className={`send-btn ${input.trim() && isConnected ? 'send-btn--active' : ''}`}
            onClick={handleSend}
            disabled={!input.trim() || !isConnected}
          >
            ↑
          </button>
        </div>
        <div className="chat__input-hint">
          Enter to send · Shift+Enter for newline · Messages persist in DynamoDB
        </div>
      </div>
    </div>
  );
}
