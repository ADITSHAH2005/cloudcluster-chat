import React from 'react';
import { formatDistanceToNow } from 'date-fns';
import './MessageBubble.css';

export default function MessageBubble({ msg, isSelf, color, avatar, prevMsg }) {
  if (msg.type === 'system') {
    return (
      <div className="sys-msg">
        <span className="sys-msg__dot" />
        <span>{msg.content}</span>
      </div>
    );
  }

  // Group consecutive messages from the same user
  const isGrouped = prevMsg &&
    prevMsg.username === msg.username &&
    prevMsg.type !== 'system' &&
    (new Date(msg.timestamp) - new Date(prevMsg.timestamp)) < 60000;

  const timeAgo = (() => {
    try {
      return formatDistanceToNow(new Date(msg.timestamp), { addSuffix: true });
    } catch { return ''; }
  })();

  return (
    <div className={`bubble-row ${isSelf ? 'bubble-row--self' : ''} ${isGrouped ? 'bubble-row--grouped' : ''}`}>
      {/* Avatar (only for first in group) */}
      {!isSelf && (
        <div className="bubble-avatar">
          {!isGrouped && <span style={{ color }}>{avatar}</span>}
        </div>
      )}

      <div className="bubble-body">
        {/* Name + time (only for first in group) */}
        {!isGrouped && (
          <div className="bubble-meta">
            {!isSelf && <span className="bubble-name" style={{ color }}>{msg.username}</span>}
            <span className="bubble-time">{timeAgo}</span>
            {msg._pending && <span className="bubble-pending">sending...</span>}
          </div>
        )}

        {/* Message content */}
        <div className={`bubble ${isSelf ? 'bubble--self' : 'bubble--other'} ${msg._pending ? 'bubble--pending' : ''}`}>
          {msg.content}
        </div>
      </div>
    </div>
  );
}
