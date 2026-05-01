# ⛨ CloudCluster Chat

> A production-grade serverless real-time group chat application built entirely on AWS — deployed as a CS3532 Cloud Security and Migration project at RV University.

## 🚀 Live App
**http://3.108.191.11:3000**

## 📖 About
CloudCluster Chat demonstrates how a full-featured real-time chat system can be built using only AWS managed and serverless services — with no dedicated servers, automatic scaling, and zero cost under the AWS Free Tier.

Users can join one of four chat rooms (#general, #cloud, #security, #devops), send real-time messages that are instantly delivered to all room members via AWS WebSocket, and reload the page to find their full chat history restored from DynamoDB.

## ☁️ AWS Architecture
Browser (React on EC2)
│
├── WebSocket ──→ API Gateway ──→ Lambda ──→ DynamoDB
│                                    │
│                                    └──→ Broadcasts to all users in room
│
└── HTTP GET ──→ API Gateway ──→ Lambda ──→ DynamoDB (load history)
CloudWatch ──→ Auto-logs every Lambda invocation
IAM ──→ Secure inter-service permissions
## 🛠️ AWS Services Used

| Service | Purpose |
|---------|---------|
| API Gateway WebSocket | Persistent real-time connections (ID: pygy2zik7h) |
| API Gateway REST | Message history endpoint (ID: hvnl0t0xgd) |
| AWS Lambda (Python 3.12) | 4 serverless functions: connect, disconnect, sendMessage, getHistory |
| Amazon DynamoDB | 2 tables: connections + messages with GSI and 7-day TTL |
| Amazon EC2 (t2.micro) | Ubuntu server hosting React frontend on port 3000 |
| Amazon CloudWatch | Auto-logging all Lambda invocations |
| AWS IAM | Lambda execution role with DynamoDB + API Gateway permissions |

## ✨ Features
- ⚡ Real-time messaging via AWS WebSocket — no page refresh needed
- 💾 Persistent message history stored in DynamoDB
- 🏠 4 chat rooms: #general #cloud #security #devops
- ⌨️ Live typing indicators broadcast to room members
- 🔄 Auto-reconnect with exponential backoff
- 😊 Emoji picker and sound notifications
- 👥 Online users list per room
- 🗑️ Automatic 7-day message cleanup via DynamoDB TTL
- 📱 Accessible to anyone with the link

## 🏗️ Tech Stack
- **Frontend:** React.js 18
- **Backend:** Python 3.12 + boto3 (AWS SDK)
- **Database:** Amazon DynamoDB (NoSQL)
- **Process Manager:** PM2
- **Deployment:** WSL Ubuntu + AWS CLI + Bash

## 📁 Project Structure
cloudcluster-chat/
├── frontend/          # React.js application
│   ├── src/
│   │   ├── components/
│   │   │   ├── ChatScreen.js
│   │   │   ├── JoinScreen.js
│   │   │   └── MessageBubble.js
│   │   ├── hooks/
│   │   │   └── useWebSocket.js
│   │   └── utils/
│   │       └── api.js
│   └── package.json
├── backend/           # Python Lambda functions
│   ├── connect.py
│   ├── disconnect.py
│   ├── send_message.py
│   └── get_history.py
└── infrastructure/    # Deployment scripts
└── deploy.sh
## 🚀 Deployment
```bash
# Deploy all AWS resources automatically
cd infrastructure
./deploy.sh

# Transfer frontend to EC2
scp -i ~/csm_022.pem -r ./frontend ubuntu@3.108.191.11:~/

# Start frontend on EC2
cd ~/frontend && npm install && npm start

# Keep app running permanently
pm2 start npm --name "cloudcluster" -- start && pm2 save
```

## 💰 AWS Cost
**Total: $0.00** — entirely within AWS Free Tier

| Service | Free Tier | Used |
|---------|-----------|------|
| Lambda | 1M requests/month | ~500 |
| API Gateway | 1M messages/month | ~500 |
| DynamoDB | 25 GB | < 1 MB |
| CloudWatch | 5 GB logs | < 1 MB |
| EC2 t2.micro | 750 hrs/month | ~720 hrs |

## 🌏 AWS Region
`ap-south-1` — Asia Pacific (Mumbai)

## 📚 Academic
**Course:** CS3532 – Cloud Security and Migration
**Institution:** RV University, School of Computer Science and Engineering
**Year:** 2025–26
