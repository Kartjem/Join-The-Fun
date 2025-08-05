# Multiplayer Tic-Tac-Toe Flutter Game

A production-ready multiplayer Tic-Tac-Toe game with Flutter frontend and Node.js backend, featuring real-time gameplay, user authentication, and automatic server discovery.

## 🚀 Quick Start

### 1. Start the Server
```bash
cd server
npm install
node server.js
```

### 2. Run the App
```bash
flutter pub get
flutter run
```

**That's it!** The app automatically finds and connects to your server.

## ✨ Key Features

**🎮 Real-time Multiplayer**
- WebSocket-based instant moves
- 3x3 Tic-Tac-Toe gameplay
- Timer controls (5/10/15 minutes)
- Game restart with 30s timer
- Move history tracking

**👥 User System**
- Registration & login
- Email verification
- Password recovery
- JWT authentication
- Online/offline status

**🤖 AI Opponent**
- Play against bot offline
- Smart AI moves

**🔍 Auto Server Discovery**
- Works on iOS simulator (`localhost:3000`)
- Works on Android emulator (`10.0.2.2:3000`)
- Scans local network for real devices
- No manual IP configuration needed

**🔒 Security**
- bcrypt password hashing
- Server-side move validation
- Input sanitization
- CORS protection

## 🧪 Demo Users

Pre-configured test accounts:
- `testuser1@example.com` / `password123`
- `testuser2@example.com` / `password123`
- `admin@example.com` / `admin123`

## 📱 Supported Platforms

- ✅ iOS (Simulator + Device)
- ✅ Android (Emulator + Device)  
- ✅ Web (Chrome)
- ✅ macOS Desktop

## 🛠️ Tech Stack

**Frontend:** Flutter, Provider state management, Material Design 3  
**Backend:** Node.js, Express, Socket.io, JWT, bcrypt  
**Database:** SQLite with Sequelize ORM  
**Email:** Nodemailer with SMTP support

## 🎯 How to Play

1. **Register/Login** - Create account or use demo users
2. **Find Opponent** - Search users or play with bot
3. **Send Invitation** - Choose game duration and invite
4. **Play Game** - Take turns, watch timer, view history
5. **Restart** - Both players can request game restart
