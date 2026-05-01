import React, { useState } from 'react';
import './JoinScreen.css';

const ROOMS = [
  { id: 'general',   icon: '◈', label: 'general',    desc: 'Open discussion' },
  { id: 'cloud',     icon: '☁', label: 'cloud',      desc: 'AWS & cloud topics' },
  { id: 'security',  icon: '⛨', label: 'security',   desc: 'Security & threats' },
  { id: 'devops',    icon: '⚙', label: 'devops',     desc: 'CI/CD & infra' },
];

const AVATARS = ['◆','▲','●','■','★','◉','▼','◗'];
const COLORS  = ['#4ade80','#60a5fa','#a78bfa','#fbbf24','#f87171','#22d3ee','#fb923c','#f472b6'];

export default function JoinScreen({ onJoin }) {
  const [username, setUsername] = useState('');
  const [room,     setRoom]     = useState('general');
  const [error,    setError]    = useState('');

  const avatarIdx = username.length % AVATARS.length;
  const color     = COLORS[avatarIdx];

  const handleJoin = (e) => {
    e.preventDefault();
    const u = username.trim();
    if (!u) { setError('Enter a username'); return; }
    if (u.length < 2) { setError('At least 2 characters'); return; }
    onJoin({ username: u, room, avatarIcon: AVATARS[avatarIdx], avatarColor: color });
  };

  return (
    <div className="join">
      {/* Background grid */}
      <div className="join__grid" />

      <div className="join__card">
        {/* Logo */}
        <div className="join__logo">
          <div className="join__logo-icon">⛨</div>
          <div>
            <div className="join__logo-name">CloudCluster</div>
            <div className="join__logo-sub">Serverless Chat · AWS WebSocket</div>
          </div>
        </div>

        {/* AWS badge */}
        <div className="join__aws-badges">
          {['API Gateway','Lambda','DynamoDB'].map(s => (
            <span key={s} className="aws-badge">{s}</span>
          ))}
        </div>

        <form className="join__form" onSubmit={handleJoin}>
          {/* Username */}
          <div className="join__field">
            <label className="join__label">Username</label>
            <div className="join__input-row">
              <div className="join__avatar" style={{ color }}>
                {username ? AVATARS[avatarIdx] : '?'}
              </div>
              <input
                className="join__input"
                placeholder="Enter your name..."
                value={username}
                maxLength={32}
                onChange={e => { setUsername(e.target.value); setError(''); }}
                autoFocus
              />
            </div>
            {error && <div className="join__error">{error}</div>}
          </div>

          {/* Room picker */}
          <div className="join__field">
            <label className="join__label">Select Room</label>
            <div className="join__rooms">
              {ROOMS.map(r => (
                <button
                  key={r.id} type="button"
                  className={`room-btn ${room === r.id ? 'room-btn--active' : ''}`}
                  onClick={() => setRoom(r.id)}
                >
                  <span className="room-btn__icon">{r.icon}</span>
                  <div>
                    <div className="room-btn__label">#{r.label}</div>
                    <div className="room-btn__desc">{r.desc}</div>
                  </div>
                </button>
              ))}
            </div>
          </div>

          <button type="submit" className="join__submit">
            Connect to #{room}
            <span className="join__submit-arrow">→</span>
          </button>
        </form>

        <div className="join__footer">
          Real-time WebSocket connection · Messages stored in DynamoDB
        </div>
      </div>
    </div>
  );
}
