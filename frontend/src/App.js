import React, { useState } from 'react';
import JoinScreen from './components/JoinScreen';
import ChatScreen from './components/ChatScreen';
import './App.css';

export default function App() {
  const [session, setSession] = useState(null); // { username, room }

  return (
    <div className="app">
      {!session
        ? <JoinScreen onJoin={setSession} />
        : <ChatScreen session={session} onLeave={() => setSession(null)} />
      }
    </div>
  );
}
