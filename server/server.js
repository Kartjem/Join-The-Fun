require('dotenv').config();
const express = require('express');
const http = require('http');
const socketIo = require('socket.io');
const cors = require('cors');
const jwt = require('jsonwebtoken');
const { v4: uuidv4 } = require('uuid');
const nodemailer = require('nodemailer');
const admin = require('firebase-admin');

if (!admin.apps.length) {
    try {
        const serviceAccount = process.env.FIREBASE_SERVICE_ACCOUNT_PATH;
        const projectId = process.env.FIREBASE_PROJECT_ID || 'tictactoe-1390645';

        if (serviceAccount) {
            admin.initializeApp({
                credential: admin.credential.cert(require(serviceAccount)),
                projectId: projectId,
            });
            console.log('Firebase Admin SDK initialized with service account');
        } else {
            admin.initializeApp({
                projectId: projectId,
            });
            console.log('Firebase Admin SDK initialized with Project ID only (development mode)');
        }
    } catch (error) {
        console.error('Failed to initialize Firebase Admin SDK:', error);
        console.error('Note: For production, you need to set up a Firebase service account key');
    }
}

const {
    sequelize,
    User,
    Game,
    GameMove,
    Invitation,
    initializeDatabase
} = require('./database');

const app = express();
const server = http.createServer(app);
const io = socketIo(server, {
    cors: {
        origin: "*",
        methods: ["GET", "POST"]
    }
});

app.use(cors());
app.use(express.json());

const JWT_SECRET = process.env.JWT_SECRET || 'your-secret-key-change-in-production';
const PORT = process.env.PORT || 3000;

const transporter = nodemailer.createTransport({
    host: process.env.SMTP_HOST || 'smtp.gmail.com',
    port: process.env.SMTP_PORT || 587,
    secure: false,
    auth: {
        user: process.env.SMTP_USER || 'your-email@gmail.com',
        pass: process.env.SMTP_PASS || 'your-app-password'
    }
});

async function sendEmail(to, subject, html) {
    try {
        if (process.env.NODE_ENV === 'development') {
            console.log(`[INVITATION] Email would be sent to ${to}: ${subject}`);
            console.log(`Content: ${html}`);
            return { success: true, messageId: 'dev-mode' };
        }

        const info = await transporter.sendMail({
            from: process.env.SMTP_FROM || 'TicTacToe Game <noreply@tictactoe.com>',
            to,
            subject,
            html
        });

        console.log('[INVITATION] Email sent:', info.messageId);
        return { success: true, messageId: info.messageId };
    } catch (error) {
        console.error('[INVITATION] Email error:', error);
        return { success: false, error: error.message };
    }
}

const connectedUsers = new Map();
const userHeartbeats = new Map();

const GameStatus = {
    WAITING: 'waiting',
    ACTIVE: 'active',
    FINISHED: 'finished',
    PAUSED: 'paused'
};

const GameResult = {
    NONE: 'none',
    PLAYER1_WIN: 'player1_win',
    PLAYER2_WIN: 'player2_win',
    DRAW: 'draw',
    FORFEIT: 'forfeit'
};

const InvitationStatus = {
    PENDING: 'pending',
    ACCEPTED: 'accepted',
    DECLINED: 'declined',
    EXPIRED: 'expired'
};

const authenticateToken = async (req, res, next) => {
    console.log(`🔐 Auth middleware called for ${req.method} ${req.path}`);

    const authHeader = req.headers.authorization;
    console.log(`🔐 Auth header: ${authHeader ? 'Present' : 'Missing'}`);

    const token = authHeader && authHeader.split(' ')[1];

    if (!token) {
        console.log('[AUTH] No token provided');
        return res.status(401).json({ message: 'Access token required' });
    }

    try {
        console.log(`🔐 Verifying token with JWT_SECRET: ${JWT_SECRET ? 'Present' : 'Missing'}`);
        const decoded = jwt.verify(token, JWT_SECRET);
        console.log(`🔐 Token decoded successfully, userId: ${decoded.userId}`);

        const user = await User.findByPk(decoded.userId);
        if (!user) {
            console.log(`[AUTH] User not found in database: ${decoded.userId}`);
            return res.status(404).json({ message: 'User not found' });
        }

        console.log(`[AUTH] User authenticated: ${user.username} (${user.id})`);
        req.user = user;
        next();
    } catch (error) {
        console.log(`[AUTH] Token verification failed: ${error.message}`);
        return res.status(403).json({ message: 'Invalid token' });
    }
};

function validatePassword(password) {
    const errors = [];

    if (password.length < 8) {
        errors.push('Password must be at least 8 characters long');
    }
    if (!/[a-z]/.test(password)) {
        errors.push('Password must contain at least one lowercase letter');
    }
    if (!/[A-Z]/.test(password)) {
        errors.push('Password must contain at least one uppercase letter');
    }
    if (!/[0-9]/.test(password)) {
        errors.push('Password must contain at least one digit');
    }
    if (!/[!@#$%^&*(),.?":{}|<>]/.test(password)) {
        errors.push('Password must contain at least one special character');
    }

    return errors;
}

function checkWinner(board) {
    const winningCombinations = [
        [0, 1, 2], [3, 4, 5], [6, 7, 8],
        [0, 3, 6], [1, 4, 7], [2, 5, 8],
        [0, 4, 8], [2, 4, 6]
    ];

    for (const combination of winningCombinations) {
        const [a, b, c] = combination;
        if (board[a] && board[a] === board[b] && board[a] === board[c]) {
            return board[a];
        }
    }

    if (board.every(cell => cell !== null)) {
        return 'draw';
    }

    return null;
}

async function lockGame(gameId, reason, durationSeconds = 30) {
    const lockExpiry = new Date(Date.now() + durationSeconds * 1000);

    const game = await Game.findByPk(gameId);
    if (!game) return null;

    await game.update({
        isLocked: true,
        lockReason: reason,
        lockExpiry: lockExpiry
    });

    console.log(`🔒 Game ${gameId} locked for ${reason}, expires at ${lockExpiry}`);
    return game;
}

async function unlockGame(gameId) {
    const game = await Game.findByPk(gameId);
    if (!game) return null;

    await game.update({
        isLocked: false,
        lockReason: null,
        lockExpiry: null
    });

    console.log(`🔓 Game ${gameId} unlocked`);
    return game;
}

async function handlePlayerDisconnection(userId) {
    console.log(`[WS] Handling disconnection for user ${userId}`);

    const activeGames = await Game.findAll({
        where: {
            [sequelize.Sequelize.Op.or]: [
                { player1Id: userId },
                { player2Id: userId }
            ],
            status: GameStatus.ACTIVE
        }
    });

    for (const game of activeGames) {
        const isPlayer1 = game.player1Id === userId;
        const disconnectionTime = new Date();

        const connectionStatus = game.connectionStatus;
        if (isPlayer1) {
            connectionStatus.player1Connected = false;
        } else {
            connectionStatus.player2Connected = false;
        }
        connectionStatus.lastActivity = disconnectionTime;

        await game.update({
            status: GameStatus.PAUSED,
            disconnectedPlayerId: userId,
            disconnectionTime: disconnectionTime,
            connectionStatus: connectionStatus,
            isLocked: true,
            lockReason: 'disconnection',
            lockExpiry: new Date(Date.now() + 2 * 60 * 1000)
        });

        const otherPlayerId = isPlayer1 ? game.player2Id : game.player1Id;
        const otherSocket = connectedUsers.get(otherPlayerId);

        if (otherSocket) {
            otherSocket.emit('player_disconnected', {
                gameId: game.id,
                disconnectedPlayer: userId,
                reconnectTimeoutMinutes: 2,
                disconnectionTime: disconnectionTime
            });
        }

        setTimeout(async () => {
            const updatedGame = await Game.findByPk(game.id);
            if (updatedGame &&
                updatedGame.status === GameStatus.PAUSED &&
                updatedGame.disconnectedPlayerId === userId) {

                const winnerResult = isPlayer1 ? GameResult.PLAYER2_WIN : GameResult.PLAYER1_WIN;

                await updatedGame.update({
                    status: GameStatus.FINISHED,
                    result: winnerResult,
                    disconnectedPlayerId: null,
                    disconnectionTime: null,
                    isLocked: false,
                    lockReason: null,
                    lockExpiry: null
                });

                if (otherSocket) {
                    otherSocket.emit('game_finished', {
                        gameId: game.id,
                        result: winnerResult,
                        reason: 'opponent_disconnected'
                    });
                }

                console.log(`[WIN] Game ${game.id} finished due to disconnection timeout`);
            }
        }, 2 * 60 * 1000);
    }
}

async function handlePlayerReconnection(userId) {
    console.log(`[WS] Handling reconnection for user ${userId}`);

    const pausedGames = await Game.findAll({
        where: {
            disconnectedPlayerId: userId,
            status: GameStatus.PAUSED
        }
    });

    for (const game of pausedGames) {
        const isPlayer1 = game.player1Id === userId;

        const connectionStatus = game.connectionStatus;
        if (isPlayer1) {
            connectionStatus.player1Connected = true;
        } else {
            connectionStatus.player2Connected = true;
        }
        connectionStatus.lastActivity = new Date();

        await game.update({
            status: GameStatus.ACTIVE,
            disconnectedPlayerId: null,
            disconnectionTime: null,
            connectionStatus: connectionStatus,
            isLocked: false,
            lockReason: null,
            lockExpiry: null
        });

        const player1Socket = connectedUsers.get(game.player1Id);
        const player2Socket = connectedUsers.get(game.player2Id);

        const gameData = await getGameData(game.id);

        if (player1Socket) {
            player1Socket.emit('player_reconnected', {
                gameId: game.id,
                reconnectedPlayer: userId,
                gameState: gameData
            });
        }
        if (player2Socket) {
            player2Socket.emit('player_reconnected', {
                gameId: game.id,
                reconnectedPlayer: userId,
                gameState: gameData
            });
        }

        console.log(`[WS] Game ${game.id} resumed after reconnection`);
    }
}

async function getGameData(gameId) {
    const game = await Game.findByPk(gameId, {
        include: [
            { model: User, as: 'Player1', attributes: ['username'] },
            { model: User, as: 'Player2', attributes: ['username'] },
            { model: GameMove, as: 'Moves', include: [{ model: User, as: 'Player', attributes: ['username'] }] }
        ]
    });

    if (!game) return null;

    return {
        id: game.id,
        player1Id: game.player1Id,
        player2Id: game.player2Id,
        player1Username: game.Player1?.username,
        player2Username: game.Player2?.username,
        board: game.board,
        currentTurn: game.currentTurn,
        status: game.status,
        result: game.result,
        gameDurationMinutes: game.gameDurationMinutes,
        player1RemainingTime: game.player1RemainingTime,
        player2RemainingTime: game.player2RemainingTime,
        lastMoveTime: game.lastMoveTime,
        isLocked: game.isLocked,
        lockReason: game.lockReason,
        lockExpiry: game.lockExpiry,
        connectionStatus: game.connectionStatus,
        player1RestartRequest: game.player1RestartRequest,
        player2RestartRequest: game.player2RestartRequest,
        restartRequestExpiry: game.restartRequestExpiry,
        moveHistory: game.Moves?.map(move => ({
            id: move.id,
            position: move.position,
            symbol: move.symbol,
            playerUsername: move.Player?.username,
            createdAt: move.createdAt
        })) || []
    };
}

setInterval(async () => {
    try {
        await Game.update(
            {
                player1RestartRequest: null,
                player2RestartRequest: null,
                restartRequestExpiry: null,
                isLocked: false,
                lockReason: null,
                lockExpiry: null
            },
            {
                where: {
                    restartRequestExpiry: {
                        [sequelize.Sequelize.Op.lt]: new Date()
                    }
                }
            }
        );

        const expiredLocks = await Game.findAll({
            where: {
                isLocked: true,
                lockExpiry: {
                    [sequelize.Sequelize.Op.lt]: new Date()
                }
            }
        });

        for (const game of expiredLocks) {
            await unlockGame(game.id);

            const player1Socket = connectedUsers.get(game.player1Id);
            const player2Socket = connectedUsers.get(game.player2Id);

            if (player1Socket) {
                player1Socket.emit('game_unlocked', { gameId: game.id, reason: 'timeout' });
            }
            if (player2Socket) {
                player2Socket.emit('game_unlocked', { gameId: game.id, reason: 'timeout' });
            }
        }
    } catch (error) {
        console.error('Error in periodic cleanup:', error);
    }
}, 10000);

setInterval(async () => {
    const now = new Date();
    const timeoutThreshold = 2 * 60 * 1000;

    for (const [userId, lastHeartbeat] of userHeartbeats.entries()) {
        if (now - lastHeartbeat > timeoutThreshold) {
            await handleUserDisconnection(userId);
            userHeartbeats.delete(userId);
        }
    }
}, 30000);

async function handleUserDisconnection(userId) {
    try {
        console.log(`[WS] User ${userId} disconnected, pausing their games`);

        const activeGames = await Game.findAll({
            where: {
                [sequelize.Sequelize.Op.or]: [
                    { player1Id: userId },
                    { player2Id: userId }
                ],
                status: 'active'
            }
        });

        for (const game of activeGames) {
            await pauseGameForDisconnection(game, userId);
        }

        await User.update(
            {
                isOnline: false,
                disconnectedAt: new Date(),
                connectionTimeoutAt: new Date(Date.now() + 2 * 60 * 1000)
            },
            { where: { id: userId } }
        );
    } catch (error) {
        console.error('Error handling user disconnection:', error);
    }
}

async function pauseGameForDisconnection(game, disconnectedUserId) {
    try {
        const currentState = {
            board: game.board,
            currentTurn: game.currentTurn,
            player1RemainingTime: game.player1RemainingTime,
            player2RemainingTime: game.player2RemainingTime,
            lastMoveTime: game.lastMoveTime
        };

        await game.update({
            status: 'paused',
            pauseReason: 'disconnection',
            disconnectedPlayerId: disconnectedUserId,
            disconnectionTime: new Date(),
            stateBeforePause: JSON.stringify(currentState),
            lastStableState: JSON.stringify(currentState)
        });

        const otherPlayerId = game.player1Id === disconnectedUserId ? game.player2Id : game.player1Id;
        const otherPlayerSocket = connectedUsers.get(otherPlayerId);

        if (otherPlayerSocket) {
            otherPlayerSocket.emit('opponent_disconnected', {
                gameId: game.id,
                disconnectedAt: new Date(),
                timeoutAt: new Date(Date.now() + 2 * 60 * 1000)
            });
        }
    } catch (error) {
        console.error('Error pausing game for disconnection:', error);
    }
}

app.get('/api/health', (req, res) => {
    res.json({
        status: 'ok',
        message: 'Tic-Tac-Toe server is running',
        timestamp: new Date().toISOString()
    });
});

app.post('/api/register', async (req, res) => {
    try {
        const { email, username, password } = req.body;

        const passwordErrors = validatePassword(password);
        if (passwordErrors.length > 0) {
            return res.status(400).json({
                message: 'Password does not meet requirements',
                errors: passwordErrors
            });
        }

        const existingUser = await User.findOne({
            where: {
                [sequelize.Sequelize.Op.or]: [
                    { email },
                    { username }
                ]
            }
        });

        if (existingUser) {
            if (existingUser.email === email) {
                return res.status(400).json({ message: 'Email already exists' });
            }
            if (existingUser.username === username) {
                return res.status(400).json({ message: 'Username already exists' });
            }
        }

        const user = await User.create({
            email,
            username,
            password,
            emailVerificationToken: uuidv4()
        });

        const verificationUrl = `${process.env.APP_URL || 'http://localhost:3000'}/verify-email?token=${user.emailVerificationToken}`;
        const emailResult = await sendEmail(
            email,
            'Welcome to TicTacToe - Verify Your Email',
            `
            <div style="font-family: Arial, sans-serif; max-width: 600px; margin: 0 auto;">
                <h2 style="color: #2196F3;">Welcome to TicTacToe Game!</h2>
                <p>Hi ${username},</p>
                <p>Thank you for registering! Please verify your email address to complete your registration.</p>
                <div style="text-align: center; margin: 30px 0;">
                    <a href="${verificationUrl}" 
                       style="background-color: #2196F3; color: white; padding: 12px 30px; text-decoration: none; border-radius: 5px; display: inline-block;">
                        Verify Email Address
                    </a>
                </div>
                <p style="color: #666; font-size: 14px;">
                    If the button doesn't work, copy and paste this link in your browser:<br>
                    <a href="${verificationUrl}">${verificationUrl}</a>
                </p>
                <p style="color: #666; font-size: 14px;">
                    This link will expire in 24 hours.
                </p>
            </div>
            `
        );

        const token = jwt.sign({ userId: user.id }, JWT_SECRET, { expiresIn: '7d' });

        res.status(201).json({
            message: 'User registered successfully. Please check your email for verification.',
            token,
            user: {
                id: user.id,
                email: user.email,
                username: user.username,
                isEmailVerified: user.isEmailVerified,
                isOnline: user.isOnline,
                lastSeen: user.lastSeen
            },
            emailSent: emailResult.success
        });
    } catch (error) {
        console.error('Registration error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

app.post('/api/login', async (req, res) => {
    try {
        const { email, password } = req.body;

        const user = await User.findOne({ where: { email } });
        if (!user) {
            return res.status(401).json({ message: 'Invalid credentials' });
        }

        const isValidPassword = await user.comparePassword(password);
        if (!isValidPassword) {
            return res.status(401).json({ message: 'Invalid credentials' });
        }

        await user.update({
            isOnline: true,
            lastSeen: new Date()
        });

        const token = jwt.sign({ userId: user.id }, JWT_SECRET, { expiresIn: '7d' });

        res.json({
            message: 'Login successful',
            token,
            user: {
                id: user.id,
                email: user.email,
                username: user.username,
                isEmailVerified: user.isEmailVerified,
                isOnline: user.isOnline,
                lastSeen: user.lastSeen
            }
        });
    } catch (error) {
        console.error('Login error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

app.post('/api/auth/firebase', async (req, res) => {
    try {
        const { firebaseToken, email, username } = req.body;

        if (!firebaseToken) {
            return res.status(400).json({ message: 'Firebase token is required' });
        }

        const decodedToken = await admin.auth().verifyIdToken(firebaseToken);
        const firebaseUid = decodedToken.uid;

        let user = await User.findOne({
            where: { firebaseUid: firebaseUid }
        });

        if (!user) {
            const existingUser = await User.findOne({ where: { email } });
            if (existingUser) {
                user = await existingUser.update({
                    firebaseUid: firebaseUid,
                    isEmailVerified: true,
                    emailVerificationToken: null
                });
            } else {
                const baseUsername = username || email.split('@')[0];
                const uniqueUsername = await generateUniqueUsername(baseUsername);

                user = await User.create({
                    email: email,
                    username: uniqueUsername,
                    password: '',
                    firebaseUid: firebaseUid,
                    isEmailVerified: true,
                    emailVerificationToken: null
                });
                console.log(`➕ Created Firebase user: ${email} with username: ${uniqueUsername}`);
            }
        }

        await user.update({
            isOnline: true,
            lastSeen: new Date()
        });

        const token = jwt.sign({ userId: user.id }, JWT_SECRET, { expiresIn: '7d' });

        res.json({
            message: 'Firebase authentication successful',
            token,
            user: {
                id: user.id,
                email: user.email,
                username: user.username,
                isEmailVerified: user.isEmailVerified,
                isOnline: user.isOnline,
                lastSeen: user.lastSeen
            }
        });
    } catch (error) {
        console.error('Firebase auth error:', error);
        if (error.code === 'auth/id-token-expired') {
            return res.status(401).json({ message: 'Firebase token expired' });
        }
        if (error.code === 'auth/argument-error') {
            return res.status(400).json({ message: 'Invalid Firebase token' });
        }
        res.status(500).json({ message: 'Firebase authentication failed' });
    }
});

app.post('/api/verify-email', async (req, res) => {
    try {
        const { token } = req.body;

        if (!token) {
            return res.status(400).json({ message: 'Verification token is required' });
        }

        const user = await User.findOne({
            where: { emailVerificationToken: token }
        });

        if (!user) {
            return res.status(400).json({ message: 'Invalid or expired verification token' });
        }

        await user.update({
            isEmailVerified: true,
            emailVerificationToken: null
        });

        res.json({ message: 'Email verified successfully' });
    } catch (error) {
        console.error('Email verification error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

app.post('/api/request-password-reset', async (req, res) => {
    try {
        const { email } = req.body;

        if (!email) {
            return res.status(400).json({ message: 'Email is required' });
        }

        const user = await User.findOne({ where: { email } });
        if (!user) {
            return res.json({ message: 'If the email exists, a password reset link has been sent' });
        }

        const resetToken = uuidv4();
        const resetExpiry = new Date(Date.now() + 3600000);

        await user.update({
            passwordResetToken: resetToken,
            passwordResetExpires: resetExpiry
        });

        const resetUrl = `${process.env.APP_URL || 'http://localhost:3000'}/reset-password?token=${resetToken}`;
        const emailResult = await sendEmail(
            email,
            'TicTacToe - Password Reset Request',
            `
            <div style="font-family: Arial, sans-serif; max-width: 600px; margin: 0 auto;">
                <h2 style="color: #2196F3;">Password Reset Request</h2>
                <p>Hi ${user.username},</p>
                <p>You requested a password reset for your TicTacToe account.</p>
                <div style="text-align: center; margin: 30px 0;">
                    <a href="${resetUrl}" 
                       style="background-color: #FF9800; color: white; padding: 12px 30px; text-decoration: none; border-radius: 5px; display: inline-block;">
                        Reset Password
                    </a>
                </div>
                <p style="color: #666; font-size: 14px;">
                    If the button doesn't work, copy and paste this link in your browser:<br>
                    <a href="${resetUrl}">${resetUrl}</a>
                </p>
                <p style="color: #666; font-size: 14px;">
                    This link will expire in 1 hour. If you didn't request this reset, please ignore this email.
                </p>
            </div>
            `
        );

        res.json({
            message: 'If the email exists, a password reset link has been sent',
            emailSent: emailResult.success
        });
    } catch (error) {
        console.error('Password reset request error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

app.post('/api/reset-password', async (req, res) => {
    try {
        const { token, newPassword } = req.body;

        if (!token || !newPassword) {
            return res.status(400).json({ message: 'Token and new password are required' });
        }

        const passwordErrors = [];
        if (newPassword.length < 8) {
            passwordErrors.push('Password must be at least 8 characters long');
        }
        if (!/[a-z]/.test(newPassword)) {
            passwordErrors.push('Password must contain at least one lowercase letter');
        }
        if (!/[A-Z]/.test(newPassword)) {
            passwordErrors.push('Password must contain at least one uppercase letter');
        }
        if (!/\d/.test(newPassword)) {
            passwordErrors.push('Password must contain at least one number');
        }
        if (!/[!@#$%^&*(),.?":{}|<>]/.test(newPassword)) {
            passwordErrors.push('Password must contain at least one special character');
        }

        if (passwordErrors.length > 0) {
            return res.status(400).json({
                message: 'Password does not meet requirements',
                errors: passwordErrors
            });
        }

        const user = await User.findOne({
            where: {
                passwordResetToken: token,
                passwordResetExpires: {
                    [sequelize.Sequelize.Op.gt]: new Date()
                }
            }
        });

        if (!user) {
            return res.status(400).json({ message: 'Invalid or expired reset token' });
        }

        await user.update({
            password: newPassword,
            passwordResetToken: null,
            passwordResetExpires: null
        });

        res.json({ message: 'Password reset successfully' });
    } catch (error) {
        console.error('Password reset error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

async function generateUniqueUsername(baseUsername) {
    let username = baseUsername;
    let counter = 1;

    while (await User.findOne({ where: { username } })) {
        username = `${baseUsername}${counter}`;
        counter++;
    }

    return username;
}

async function syncFirebaseUsers() {
    console.log('[SYNC] Starting Firebase users sync...');
    try {
        if (!admin.apps.length) {
            console.error('[ERROR] Firebase Admin SDK not initialized');
            return;
        }

        const listUsersResult = await admin.auth().listUsers();
        const firebaseUsers = listUsersResult.users;
        console.log(`📥 Found ${firebaseUsers.length} Firebase users`);

        let syncedCount = 0;
        for (const firebaseUser of firebaseUsers) {
            if (firebaseUser.email && firebaseUser.emailVerified) {
                try {
                    let localUser = await User.findOne({
                        where: { firebaseUid: firebaseUser.uid }
                    });

                    if (!localUser) {
                        localUser = await User.findOne({ where: { email: firebaseUser.email } });

                        if (localUser) {
                            await localUser.update({
                                firebaseUid: firebaseUser.uid,
                                isEmailVerified: true,
                                emailVerificationToken: null
                            });
                            console.log(`[SYNC] Updated existing user: ${firebaseUser.email}`);
                            syncedCount++;
                        } else {
                            const baseUsername = firebaseUser.displayName || firebaseUser.email.split('@')[0];
                            const uniqueUsername = await generateUniqueUsername(baseUsername);

                            await User.create({
                                email: firebaseUser.email,
                                username: uniqueUsername,
                                password: '',
                                firebaseUid: firebaseUser.uid,
                                isEmailVerified: true,
                                emailVerificationToken: null
                            });
                            console.log(`➕ Created new user: ${firebaseUser.email} with username: ${uniqueUsername}`);
                            syncedCount++;
                        }
                    } else {
                        console.log(`[OK] User already synced: ${firebaseUser.email}`);
                    }
                } catch (userError) {
                    console.error(`[ERROR] Error syncing user ${firebaseUser.email}:`, userError);
                    continue;
                }
            } else {
                console.log(`⚠️ Skipping unverified user: ${firebaseUser.email || firebaseUser.uid}`);
            }
        }
        console.log(`[OK] Firebase sync completed. Synced ${syncedCount} users.`);
    } catch (error) {
        console.error('[ERROR] Firebase sync error:', error);
        if (error.code === 'app/no-app') {
            console.error('💡 Hint: Firebase Admin SDK is not properly initialized');
        } else if (error.code === 'auth/insufficient-permission') {
            console.error('💡 Hint: Firebase service account lacks required permissions');
        }
    }
}

app.get('/api/users/search', authenticateToken, async (req, res) => {
    try {
        const { query } = req.query;
        const currentUserId = req.user.id;

        await syncFirebaseUsers();

        let whereCondition = {
            id: { [sequelize.Sequelize.Op.ne]: currentUserId }
        };

        if (query && query.length > 0) {
            whereCondition = {
                [sequelize.Sequelize.Op.and]: [
                    {
                        [sequelize.Sequelize.Op.or]: [
                            { username: { [sequelize.Sequelize.Op.like]: `%${query}%` } },
                            { email: { [sequelize.Sequelize.Op.like]: `%${query}%` } }
                        ]
                    },
                    {
                        id: { [sequelize.Sequelize.Op.ne]: currentUserId }
                    }
                ]
            };
        }

        const users = await User.findAll({
            where: whereCondition,
            attributes: ['id', 'username', 'email', 'isOnline', 'lastSeen'],
            order: [['isOnline', 'DESC'], ['lastSeen', 'DESC']],
            limit: 20
        });

        res.json({ users });
    } catch (error) {
        console.error('Search error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

app.post('/api/invitations', authenticateToken, async (req, res) => {
    console.log('[INVITATION] Invitation request received');
    console.log('[INVITATION] Request body:', req.body);
    console.log('[INVITATION] From user:', req.user.username, '(', req.user.id, ')');

    try {
        const { toUserId, gameDurationMinutes = 10 } = req.body;
        const fromUserId = req.user.id;

        console.log(`[INVITATION] Invitation: ${fromUserId} -> ${toUserId}`);

        if (fromUserId === toUserId) {
            console.log('[ERROR] Cannot invite yourself');
            return res.status(400).json({ message: 'Cannot invite yourself' });
        }

        const toUser = await User.findByPk(toUserId);
        if (!toUser) {
            console.log(`[ERROR] User not found: ${toUserId}`);
            return res.status(404).json({ message: 'User not found' });
        }

        console.log(`[INVITATION] Target user found: ${toUser.username} (${toUser.id})`);

        const existingInvitation = await Invitation.findOne({
            where: {
                fromUserId,
                toUserId,
                status: InvitationStatus.PENDING,
                expiresAt: { [sequelize.Sequelize.Op.gt]: new Date() }
            }
        });

        if (existingInvitation) {
            console.log('[ERROR] Active invitation already exists');
            return res.status(400).json({ message: 'Active invitation already exists' });
        }

        console.log('[INVITATION] Creating invitation...');
        const invitation = await Invitation.create({
            fromUserId,
            toUserId,
            gameDurationMinutes,
            expiresAt: new Date(Date.now() + 5 * 60 * 1000)
        });

        console.log(`[OK] Invitation created with ID: ${invitation.id}`);

        const fullInvitation = await Invitation.findByPk(invitation.id, {
            include: [
                { model: User, as: 'FromUser', attributes: ['id', 'username', 'email'] },
                { model: User, as: 'ToUser', attributes: ['id', 'username', 'email'] }
            ]
        });

        console.log('[INVITATION] Full invitation:', fullInvitation.toJSON());

        const toUserSocket = connectedUsers.get(toUserId);
        console.log(`[INVITATION] Target user socket: ${toUserSocket ? 'Connected' : 'Not connected'}`);

        if (toUserSocket) {
            const socketData = {
                id: fullInvitation.id,
                fromUser: fullInvitation.FromUser,
                gameDurationMinutes: fullInvitation.gameDurationMinutes,
                createdAt: fullInvitation.createdAt,
                expiresAt: fullInvitation.expiresAt
            };
            console.log('[INVITATION] Sending socket event:', socketData);
            toUserSocket.emit('invitation_received', socketData);
        }

        console.log('[OK] Sending success response');
        res.status(201).json({
            message: 'Invitation sent successfully',
            invitation: fullInvitation
        });
    } catch (error) {
        console.error('[ERROR] Invitation error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

app.get('/api/invitations', authenticateToken, async (req, res) => {
    try {
        const userId = req.user.id;
        const type = req.query.type;

        let whereCondition;

        if (type === 'sent') {
            whereCondition = {
                fromUserId: userId,
                status: InvitationStatus.PENDING,
                expiresAt: { [sequelize.Sequelize.Op.gt]: new Date() }
            };
        } else if (type === 'received') {
            whereCondition = {
                toUserId: userId,
                status: InvitationStatus.PENDING,
                expiresAt: { [sequelize.Sequelize.Op.gt]: new Date() }
            };
        } else {
            whereCondition = {
                [sequelize.Sequelize.Op.or]: [
                    { toUserId: userId },
                    { fromUserId: userId }
                ],
                status: InvitationStatus.PENDING,
                expiresAt: { [sequelize.Sequelize.Op.gt]: new Date() }
            };
        }

        const invitations = await Invitation.findAll({
            where: whereCondition,
            include: [
                { model: User, as: 'FromUser', attributes: ['id', 'username', 'email'] },
                { model: User, as: 'ToUser', attributes: ['id', 'username', 'email'] }
            ],
            order: [['createdAt', 'DESC']]
        });

        if (invitations.length > 0 || !req.headers['x-polling']) {
            console.log(`[INVITATION] Found ${invitations.length} invitations for ${req.user.username} (type: ${type || 'all'})`);
            if (invitations.length > 0) {
                console.log(`[INVITATION] Invitations: ${invitations.map(inv => `${inv.FromUser.username} -> ${inv.ToUser.username}`).join(', ')}`);
            }
        }

        res.json({ invitations });
    } catch (error) {
        console.error('Get invitations error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

app.post('/api/invitations/:id/respond', authenticateToken, async (req, res) => {
    try {
        const { id } = req.params;
        const { accept } = req.body;
        const userId = req.user.id;

        console.log(`[INVITATION] Invitation response: ID=${id}, accept=${accept}, userId=${userId}, username=${req.user.username}`);

        const invitation = await Invitation.findOne({
            where: {
                id,
                toUserId: userId,
                status: InvitationStatus.PENDING,
                expiresAt: { [sequelize.Sequelize.Op.gt]: new Date() }
            },
            include: [
                { model: User, as: 'FromUser', attributes: ['id', 'username'] },
                { model: User, as: 'ToUser', attributes: ['id', 'username'] }
            ]
        });

        if (!invitation) {
            console.log(`[ERROR] Invitation not found: ID=${id}, toUserId should be=${userId}`);

            const anyInvitation = await Invitation.findByPk(id, {
                include: [
                    { model: User, as: 'FromUser', attributes: ['id', 'username'] },
                    { model: User, as: 'ToUser', attributes: ['id', 'username'] }
                ]
            });

            if (anyInvitation) {
                console.log(`[INVITATION] Found invitation but wrong recipient: from=${anyInvitation.FromUser.username} to=${anyInvitation.ToUser.username}, status=${anyInvitation.status}, current user=${req.user.username}`);
            } else {
                console.log(`[INVITATION] No invitation found with ID: ${id}`);
            }

            return res.status(404).json({ message: 'Invitation not found or expired' });
        }

        console.log(`[OK] Found invitation: from=${invitation.FromUser.username} to=${invitation.ToUser.username}`);

        if (accept) {
            console.log(`[GAME] Creating game between ${invitation.FromUser.username} and ${invitation.ToUser.username}`);

            const game = await Game.create({
                player1Id: invitation.fromUserId,
                player2Id: invitation.toUserId,
                gameDurationMinutes: invitation.gameDurationMinutes,
                player1RemainingTime: invitation.gameDurationMinutes * 60,
                player2RemainingTime: invitation.gameDurationMinutes * 60,
                status: GameStatus.ACTIVE,
                lastMoveTime: new Date()
            });

            console.log(`[OK] Game created with ID: ${game.id}`);

            startGameTimer(game.id);

            await invitation.update({
                status: InvitationStatus.ACCEPTED,
                gameId: game.id
            });

            const player1Socket = connectedUsers.get(invitation.fromUserId);
            const player2Socket = connectedUsers.get(invitation.toUserId);

            console.log(`[WS] Sockets: Player1=${player1Socket ? 'Connected' : 'Not connected'}, Player2=${player2Socket ? 'Connected' : 'Not connected'}`);

            const gameData = {
                id: game.id,
                player1Id: game.player1Id,
                player2Id: game.player2Id,
                player1Username: invitation.FromUser.username,
                player2Username: invitation.ToUser.username,
                board: game.board,
                currentTurn: game.currentTurn,
                status: game.status,
                result: game.result,
                gameDurationMinutes: game.gameDurationMinutes,
                player1RemainingTime: game.player1RemainingTime,
                player2RemainingTime: game.player2RemainingTime,
                lastMoveTime: game.lastMoveTime,
                moveHistory: []
            };

            if (player1Socket) {
                player1Socket.emit('game_started', gameData);
                console.log(`[SEND] Sent game_started to Player1: ${invitation.FromUser.username}`);
            }
            if (player2Socket) {
                player2Socket.emit('game_started', gameData);
                console.log(`[SEND] Sent game_started to Player2: ${invitation.ToUser.username}`);
            }

            console.log(`[OK] Invitation accepted, game started: ${game.id}`);
            res.json({
                message: 'Invitation accepted, game started',
                game: gameData
            });
        } else {
            console.log(`[ERROR] Invitation declined by ${req.user.username}`);
            await invitation.update({ status: InvitationStatus.DECLINED });

            const fromUserSocket = connectedUsers.get(invitation.fromUserId);
            if (fromUserSocket) {
                fromUserSocket.emit('invitation_declined', {
                    invitationId: invitation.id,
                    fromUser: invitation.ToUser.username
                });
                console.log(`[SEND] Sent invitation_declined to ${invitation.FromUser.username}`);
            }

            res.json({ message: 'Invitation declined' });
        }
    } catch (error) {
        console.error('[ERROR] Respond to invitation error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

app.get('/api/games/:id', authenticateToken, async (req, res) => {
    try {
        const { id } = req.params;
        const userId = req.user.id;

        const game = await Game.findByPk(id, {
            include: [
                { model: User, as: 'Player1', attributes: ['id', 'username'] },
                { model: User, as: 'Player2', attributes: ['id', 'username'] },
                { model: GameMove, as: 'Moves', include: [{ model: User, as: 'Player', attributes: ['username'] }] }
            ]
        });

        if (!game) {
            return res.status(404).json({ message: 'Game not found' });
        }

        if (game.player1Id !== userId && game.player2Id !== userId) {
            return res.status(403).json({ message: 'You are not part of this game' });
        }

        const gameData = {
            id: game.id,
            player1Id: game.player1Id,
            player2Id: game.player2Id,
            player1Username: game.Player1?.username,
            player2Username: game.Player2?.username,
            board: game.board,
            currentTurn: game.currentTurn,
            status: game.status,
            result: game.result,
            gameDurationMinutes: game.gameDurationMinutes,
            player1RemainingTime: game.player1RemainingTime,
            player2RemainingTime: game.player2RemainingTime,
            lastMoveTime: game.lastMoveTime,
            isLocked: game.isLocked,
            lockReason: game.lockReason,
            lockExpiry: game.lockExpiry,
            connectionStatus: game.connectionStatus,
            player1RestartRequest: game.player1RestartRequest,
            player2RestartRequest: game.player2RestartRequest,
            restartRequestExpiry: game.restartRequestExpiry,
            disconnectedPlayerId: game.disconnectedPlayerId,
            disconnectionTime: game.disconnectionTime,
            moveHistory: game.Moves.map(move => ({
                position: move.position,
                symbol: move.symbol,
                timestamp: move.createdAt,
                playerId: move.playerId,
                playerUsername: move.Player?.username
            }))
        };

        res.json({ game: gameData });
    } catch (error) {
        console.error('Get game error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

app.post('/api/games/:id/move', authenticateToken, async (req, res) => {
    try {
        const { id } = req.params;
        const { position } = req.body;
        const userId = req.user.id;

        console.log(`[GAME] Move request: Game ${id}, Position ${position}, User ${userId}`);

        const game = await Game.findByPk(id, {
            include: [
                { model: User, as: 'Player1', attributes: ['username'] },
                { model: User, as: 'Player2', attributes: ['username'] }
            ]
        });

        if (!game) {
            console.log('[ERROR] Game not found');
            return res.status(404).json({ message: 'Game not found' });
        }

        if (game.status !== GameStatus.ACTIVE) {
            console.log(`[ERROR] Game not active: ${game.status}`);
            return res.status(400).json({ message: 'Game is not active' });
        }

        if (game.isLocked) {
            console.log(`[ERROR] Game is locked: ${game.lockReason}`);
            return res.status(400).json({
                message: `Game is locked due to ${game.lockReason}`,
                lockReason: game.lockReason,
                lockExpiry: game.lockExpiry
            });
        }

        const isPlayer1 = game.player1Id === userId;
        const isPlayer2 = game.player2Id === userId;

        if (!isPlayer1 && !isPlayer2) {
            console.log('[ERROR] User not part of game');
            return res.status(403).json({ message: 'You are not part of this game' });
        }

        const expectedTurn = isPlayer1 ? 'x' : 'o';
        if (game.currentTurn !== expectedTurn) {
            console.log(`[ERROR] Wrong turn: expected ${expectedTurn}, current ${game.currentTurn}`);
            return res.status(400).json({ message: 'Not your turn' });
        }

        if (position < 0 || position > 8 || game.board[position] !== null) {
            console.log(`[ERROR] Invalid position: ${position}, board: ${game.board}`);
            return res.status(400).json({ message: 'Invalid move' });
        }

        const newBoard = [...game.board];
        newBoard[position] = game.currentTurn;

        await GameMove.create({
            gameId: game.id,
            playerId: userId,
            position,
            symbol: game.currentTurn
        });

        const winner = checkWinner(newBoard);
        let newStatus = game.status;
        let newResult = game.result;

        if (winner) {
            newStatus = GameStatus.FINISHED;
            if (winner === 'draw') {
                newResult = GameResult.DRAW;
            } else if (winner === 'x') {
                newResult = GameResult.PLAYER1_WIN;
            } else {
                newResult = GameResult.PLAYER2_WIN;
            }

            stopGameTimer(id);
        }

        await game.update({
            board: newBoard,
            currentTurn: game.currentTurn === 'x' ? 'o' : 'x',
            status: newStatus,
            result: newResult,
            lastMoveTime: new Date()
        });

        console.log(`[OK] Move successful: ${game.currentTurn} at position ${position}`);

        const updatedGame = await Game.findByPk(id, {
            include: [
                { model: User, as: 'Player1', attributes: ['username'] },
                { model: User, as: 'Player2', attributes: ['username'] },
                { model: GameMove, as: 'Moves', include: [{ model: User, as: 'Player', attributes: ['username'] }] }
            ]
        });

        const gameData = {
            id: updatedGame.id,
            player1Id: updatedGame.player1Id,
            player2Id: updatedGame.player2Id,
            player1Username: updatedGame.Player1?.username,
            player2Username: updatedGame.Player2?.username,
            board: updatedGame.board,
            currentTurn: updatedGame.currentTurn,
            status: updatedGame.status,
            result: updatedGame.result,
            gameDurationMinutes: updatedGame.gameDurationMinutes,
            player1RemainingTime: updatedGame.player1RemainingTime,
            player2RemainingTime: updatedGame.player2RemainingTime,
            lastMoveTime: updatedGame.lastMoveTime,
            moveHistory: updatedGame.Moves.map(move => ({
                position: move.position,
                symbol: move.symbol,
                timestamp: move.createdAt,
                playerId: move.playerId,
                playerUsername: move.Player?.username
            }))
        };

        const player1Socket = connectedUsers.get(updatedGame.player1Id);
        const player2Socket = connectedUsers.get(updatedGame.player2Id);

        if (player1Socket) {
            player1Socket.emit('game_state', gameData);
        }
        if (player2Socket) {
            player2Socket.emit('game_state', gameData);
        }

        res.json({
            message: 'Move successful',
            game: gameData
        });
    } catch (error) {
        console.error('Make move error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

app.post('/api/games/:id/restart', authenticateToken, async (req, res) => {
    try {
        const { id } = req.params;
        const userId = req.user.id;

        const game = await Game.findByPk(id, {
            include: [
                { model: User, as: 'Player1', attributes: ['username'] },
                { model: User, as: 'Player2', attributes: ['username'] }
            ]
        });

        if (!game) {
            return res.status(404).json({ message: 'Game not found' });
        }

        if (game.player1Id !== userId && game.player2Id !== userId) {
            return res.status(403).json({ message: 'You are not part of this game' });
        }

        if (game.status !== GameStatus.FINISHED) {
            return res.status(400).json({ message: 'Can only restart finished games' });
        }

        if (game.isLocked && game.lockReason !== 'restart_request') {
            return res.status(400).json({
                message: `Game is locked due to ${game.lockReason}`,
                lockExpiry: game.lockExpiry
            });
        }

        const isPlayer1 = game.player1Id === userId;
        const restartField = isPlayer1 ? 'player1RestartRequest' : 'player2RestartRequest';
        const otherRestartField = isPlayer1 ? 'player2RestartRequest' : 'player1RestartRequest';

        const restartExpiry = new Date(Date.now() + 30 * 1000);

        await game.update({
            [restartField]: restartExpiry,
            restartRequestExpiry: restartExpiry,
            isLocked: true,
            lockReason: 'restart_request',
            lockExpiry: restartExpiry
        });

        console.log(`[SYNC] Restart request from ${isPlayer1 ? 'Player1' : 'Player2'} for game ${id}`);

        setTimeout(async () => {
            try {
                const currentGame = await Game.findByPk(id);
                if (currentGame &&
                    currentGame.isLocked &&
                    currentGame.lockReason === 'restart_request' &&
                    currentGame.restartRequestExpiry &&
                    new Date() >= new Date(currentGame.restartRequestExpiry)) {

                    console.log(`[SYNC] Restart request expired for game ${id}`);

                    await currentGame.update({
                        player1RestartRequest: null,
                        player2RestartRequest: null,
                        restartRequestExpiry: null,
                        isLocked: false,
                        lockReason: null,
                        lockExpiry: null
                    });

                    const player1Socket = connectedUsers.get(currentGame.player1Id);
                    const player2Socket = connectedUsers.get(currentGame.player2Id);

                    if (player1Socket) {
                        player1Socket.emit('restart_request_expired', { gameId: id });
                    }
                    if (player2Socket) {
                        player2Socket.emit('restart_request_expired', { gameId: id });
                    }
                }
            } catch (error) {
                console.error(`[SYNC] Error handling restart expiry for game ${id}:`, error);
            }
        }, 30000);
        if (game[otherRestartField] && new Date(game[otherRestartField]) > new Date()) {
            console.log(`[SYNC] Both players agreed to restart game ${id}`);

            await game.update({
                board: [null, null, null, null, null, null, null, null, null],
                currentTurn: 'x',
                status: GameStatus.ACTIVE,
                result: GameResult.NONE,
                player1RemainingTime: game.gameDurationMinutes * 60,
                player2RemainingTime: game.gameDurationMinutes * 60,
                lastMoveTime: new Date(),
                player1RestartRequest: null,
                player2RestartRequest: null,
                restartRequestExpiry: null,
                isLocked: false,
                lockReason: null,
                lockExpiry: null
            });

            await GameMove.destroy({ where: { gameId: game.id } });

            startGameTimer(game.id);

            const gameData = await getGameData(game.id);

            const player1Socket = connectedUsers.get(game.player1Id);
            const player2Socket = connectedUsers.get(game.player2Id);

            if (player1Socket) {
                player1Socket.emit('game_restarted', gameData);
            }
            if (player2Socket) {
                player2Socket.emit('game_restarted', gameData);
            }

            res.json({
                message: 'Game restarted successfully',
                game: gameData
            });
        } else {
            const otherPlayerId = isPlayer1 ? game.player2Id : game.player1Id;
            const otherSocket = connectedUsers.get(otherPlayerId);

            if (otherSocket) {
                otherSocket.emit('restart_requested', {
                    gameId: game.id,
                    fromPlayer: isPlayer1 ? game.Player1.username : game.Player2.username,
                    expiresAt: restartExpiry,
                    timeoutSeconds: 30
                });
            }

            const requestingSocket = connectedUsers.get(userId);
            if (requestingSocket) {
                requestingSocket.emit('restart_request_sent', {
                    gameId: game.id,
                    expiresAt: restartExpiry,
                    timeoutSeconds: 30
                });
            }

            res.json({
                message: 'Restart request sent, waiting for opponent response',
                expiresAt: restartExpiry,
                timeoutSeconds: 30
            });
        }
    } catch (error) {
        console.error('Restart game error:', error);
        res.status(500).json({ message: 'Server error during restart' });
    }
});

app.post('/api/games/:id/restart/decline', authenticateToken, async (req, res) => {
    try {
        const { id } = req.params;
        const userId = req.user.id;

        const game = await Game.findByPk(id, {
            include: [
                { model: User, as: 'Player1', attributes: ['username'] },
                { model: User, as: 'Player2', attributes: ['username'] }
            ]
        });

        if (!game) {
            return res.status(404).json({ message: 'Game not found' });
        }

        if (game.player1Id !== userId && game.player2Id !== userId) {
            return res.status(403).json({ message: 'You are not part of this game' });
        }

        await game.update({
            player1RestartRequest: null,
            player2RestartRequest: null,
            restartRequestExpiry: null,
            isLocked: false,
            lockReason: null,
            lockExpiry: null
        });

        const isPlayer1 = game.player1Id === userId;
        const otherPlayerId = isPlayer1 ? game.player2Id : game.player1Id;
        const otherSocket = connectedUsers.get(otherPlayerId);

        if (otherSocket) {
            otherSocket.emit('restart_declined', {
                gameId: game.id,
                declinedBy: isPlayer1 ? game.Player1.username : game.Player2.username
            });
        }

        res.json({ message: 'Restart request declined' });
    } catch (error) {
        console.error('Decline restart error:', error);
        res.status(500).json({ message: 'Server error' });
    }
});

app.post('/api/games/:id/recover', authenticateToken, async (req, res) => {
    try {
        const { id } = req.params;
        const userId = req.user.id;
        const { errorType } = req.body;

        console.log(`🔧 Error recovery request for game ${id}, error type: ${errorType}`);

        const game = await Game.findByPk(id, {
            include: [
                { model: User, as: 'Player1', attributes: ['username'] },
                { model: User, as: 'Player2', attributes: ['username'] }
            ]
        });

        if (!game) {
            return res.status(404).json({ message: 'Game not found' });
        }

        if (game.player1Id !== userId && game.player2Id !== userId) {
            return res.status(403).json({ message: 'You are not part of this game' });
        }

        if (errorType === 'non-critical') {
            const gameData = await getGameData(game.id);

            const player1Socket = connectedUsers.get(game.player1Id);
            const player2Socket = connectedUsers.get(game.player2Id);

            if (player1Socket) {
                player1Socket.emit('game_recovered', {
                    gameId: game.id,
                    gameState: gameData,
                    recoveryType: 'state_reload'
                });
            }
            if (player2Socket) {
                player2Socket.emit('game_recovered', {
                    gameId: game.id,
                    gameState: gameData,
                    recoveryType: 'state_reload'
                });
            }

            res.json({
                message: 'Game recovered to last stable state',
                game: gameData
            });
        }
        else if (errorType === 'critical') {
            await game.update({
                status: GameStatus.PAUSED,
                isLocked: true,
                lockReason: 'error_recovery'
            });

            const player1Socket = connectedUsers.get(game.player1Id);
            const player2Socket = connectedUsers.get(game.player2Id);

            if (player1Socket) {
                player1Socket.emit('critical_error_redirect', {
                    gameId: game.id,
                    errorMessage: 'Critical error occurred. Redirecting to lobby.',
                    redirectTo: 'lobby'
                });
            }
            if (player2Socket) {
                player2Socket.emit('critical_error_redirect', {
                    gameId: game.id,
                    errorMessage: 'Critical error occurred. Redirecting to lobby.',
                    redirectTo: 'lobby'
                });
            }

            res.json({
                message: 'Critical error detected, players redirected to lobby',
                redirectTo: 'lobby'
            });
        } else {
            res.status(400).json({ message: 'Invalid error type' });
        }

    } catch (error) {
        console.error('Error recovery failed:', error);
        res.status(500).json({ message: 'Error recovery failed' });
    }
});

const activeGameTimers = new Map();

function startGameTimer(gameId) {
    if (activeGameTimers.has(gameId)) {
        clearInterval(activeGameTimers.get(gameId));
    }

    const timer = setInterval(async () => {
        try {
            const game = await Game.findByPk(gameId, {
                include: [
                    { model: User, as: 'Player1', attributes: ['username'] },
                    { model: User, as: 'Player2', attributes: ['username'] },
                    { model: GameMove, as: 'Moves', include: [{ model: User, as: 'Player', attributes: ['username'] }] }
                ]
            });

            if (!game || game.status !== GameStatus.ACTIVE) {
                clearInterval(timer);
                activeGameTimers.delete(gameId);
                return;
            }

            if (game.isLocked) {
                console.log(`[TIMER] Game ${gameId} is locked (${game.lockReason}), timer paused`);
                return;
            }

            const now = new Date();

            let newPlayer1Time = game.player1RemainingTime;
            let newPlayer2Time = game.player2RemainingTime;

            if (game.currentTurn === 'x') {
                newPlayer1Time = Math.max(0, game.player1RemainingTime - 1);
                console.log(`[TIMER] Game ${gameId}: Player1 time: ${game.player1RemainingTime} -> ${newPlayer1Time}`);
            } else {
                newPlayer2Time = Math.max(0, game.player2RemainingTime - 1);
                console.log(`[TIMER] Game ${gameId}: Player2 time: ${game.player2RemainingTime} -> ${newPlayer2Time}`);
            }

            if (newPlayer1Time <= 0 || newPlayer2Time <= 0) {
                const timeoutResult = newPlayer1Time <= 0 ? GameResult.PLAYER2_WIN : GameResult.PLAYER1_WIN;

                await game.update({
                    status: GameStatus.FINISHED,
                    result: timeoutResult,
                    player1RemainingTime: newPlayer1Time,
                    player2RemainingTime: newPlayer2Time
                });

                console.log(`[TIMER] Game ${gameId} ended due to timeout: ${timeoutResult}`);

                clearInterval(timer);
                activeGameTimers.delete(gameId);

                const finalGameData = {
                    id: game.id,
                    player1Id: game.player1Id,
                    player2Id: game.player2Id,
                    player1Username: game.Player1?.username,
                    player2Username: game.Player2?.username,
                    board: game.board,
                    currentTurn: game.currentTurn,
                    status: game.status,
                    result: game.result,
                    gameDurationMinutes: game.gameDurationMinutes,
                    player1RemainingTime: newPlayer1Time,
                    player2RemainingTime: newPlayer2Time,
                    lastMoveTime: game.lastMoveTime,
                    moveHistory: game.Moves.map(move => ({
                        position: move.position,
                        symbol: move.symbol,
                        timestamp: move.createdAt,
                        playerId: move.playerId,
                        playerUsername: move.Player?.username
                    }))
                };

                io.to(`game_${gameId}`).emit('game_state', finalGameData);
                return;
            }

            if (newPlayer1Time !== game.player1RemainingTime || newPlayer2Time !== game.player2RemainingTime) {
                await game.update({
                    player1RemainingTime: newPlayer1Time,
                    player2RemainingTime: newPlayer2Time
                });

                const gameData = {
                    id: game.id,
                    player1Id: game.player1Id,
                    player2Id: game.player2Id,
                    player1Username: game.Player1?.username,
                    player2Username: game.Player2?.username,
                    board: game.board,
                    currentTurn: game.currentTurn,
                    status: game.status,
                    result: game.result,
                    gameDurationMinutes: game.gameDurationMinutes,
                    player1RemainingTime: newPlayer1Time,
                    player2RemainingTime: newPlayer2Time,
                    lastMoveTime: game.lastMoveTime,
                    moveHistory: game.Moves.map(move => ({
                        position: move.position,
                        symbol: move.symbol,
                        timestamp: move.createdAt,
                        playerId: move.playerId,
                        playerUsername: move.Player?.username
                    }))
                };

                io.to(`game_${gameId}`).emit('game_state', gameData);
                console.log(`[TIMER] Updated game ${gameId}: Player1: ${newPlayer1Time}s, Player2: ${newPlayer2Time}s`);
            }

        } catch (error) {
            console.error(`[TIMER] Error updating game ${gameId}:`, error);
            clearInterval(timer);
            activeGameTimers.delete(gameId);
        }
    }, 1000);

    activeGameTimers.set(gameId, timer);
    console.log(`[TIMER] Started timer for game ${gameId}`);
}

function stopGameTimer(gameId) {
    if (activeGameTimers.has(gameId)) {
        clearInterval(activeGameTimers.get(gameId));
        activeGameTimers.delete(gameId);
        console.log(`[TIMER] Stopped timer for game ${gameId}`);
    }
}

io.on('connection', async (socket) => {
    console.log('[WS] User connected:', socket.id);

    const token = socket.handshake.auth?.token;
    if (token) {
        try {
            const decoded = jwt.verify(token, JWT_SECRET);
            const user = await User.findByPk(decoded.userId);

            if (user) {
                socket.userId = user.id;
                connectedUsers.set(user.id, socket);

                await user.update({
                    isOnline: true,
                    lastSeen: new Date()
                });

                console.log(`[OK] User auto-authenticated: ${user.username} (${user.id})`);

                socket.emit('authenticated', {
                    userId: user.id,
                    username: user.username
                });
            } else {
                console.log('[ERROR] Invalid user in token');
                socket.emit('authentication_failed', { message: 'Invalid user' });
            }
        } catch (error) {
            console.log('[ERROR] Invalid token:', error.message);
            socket.emit('authentication_failed', { message: 'Invalid token' });
        }
    } else {
        console.log('⚠️ No token provided in auth');
    }

    socket.on('authenticate', async (token) => {
        try {
            const decoded = jwt.verify(token, JWT_SECRET);
            const user = await User.findByPk(decoded.userId);

            if (user) {
                socket.userId = user.id;
                connectedUsers.set(user.id, socket);

                await user.update({
                    isOnline: true,
                    lastSeen: new Date()
                });

                socket.emit('authenticated', {
                    userId: user.id,
                    username: user.username
                });

                console.log(`[OK] User manually authenticated: ${user.username} (${user.id})`);
            } else {
                socket.emit('authentication_failed', { message: 'Invalid token' });
            }
        } catch (error) {
            socket.emit('authentication_failed', { message: 'Invalid token' });
        }
    });

    socket.on('join_game', async (data) => {
        try {
            console.log('[GAME] join_game received:', typeof data, data);

            const gameId = typeof data === 'string' ? data : (data && data.gameId ? data.gameId : null);

            console.log('[GAME] Extracted gameId:', gameId, typeof gameId);

            if (!gameId) {
                console.log('[GAME] Game ID is missing or invalid');
                socket.emit('error', { message: 'Game ID is required' });
                return;
            }

            console.log(`[GAME] User ${socket.userId} joining game: ${gameId}`);

            const game = await Game.findByPk(gameId, {
                include: [
                    { model: User, as: 'Player1', attributes: ['username'] },
                    { model: User, as: 'Player2', attributes: ['username'] },
                    { model: GameMove, as: 'Moves', include: [{ model: User, as: 'Player', attributes: ['username'] }] }
                ]
            });

            if (!game) {
                socket.emit('error', { message: 'Game not found' });
                return;
            }

            if (game.player1Id !== socket.userId && game.player2Id !== socket.userId) {
                socket.emit('error', { message: 'You are not part of this game' });
                return;
            }

            socket.join(`game_${gameId}`);

            const gameData = {
                id: game.id,
                player1Id: game.player1Id,
                player2Id: game.player2Id,
                player1Username: game.Player1?.username,
                player2Username: game.Player2?.username,
                board: game.board,
                currentTurn: game.currentTurn,
                status: game.status,
                result: game.result,
                gameDurationMinutes: game.gameDurationMinutes,
                player1RemainingTime: game.player1RemainingTime,
                player2RemainingTime: game.player2RemainingTime,
                lastMoveTime: game.lastMoveTime,
                moveHistory: game.Moves.map(move => ({
                    position: move.position,
                    symbol: move.symbol,
                    timestamp: move.createdAt,
                    playerId: move.playerId,
                    playerUsername: move.Player?.username
                }))
            };

            socket.emit('game_state', gameData);
        } catch (error) {
            console.error('Join game error:', error);
            socket.emit('error', { message: 'Server error' });
        }
    });

    socket.on('make_move', async (data) => {
        try {
            const { gameId, position } = data;
            const userId = socket.userId;

            const game = await Game.findByPk(gameId, {
                include: [
                    { model: User, as: 'Player1', attributes: ['username'] },
                    { model: User, as: 'Player2', attributes: ['username'] }
                ]
            });

            if (!game) {
                socket.emit('error', { message: 'Game not found' });
                return;
            }

            if (game.status !== GameStatus.ACTIVE) {
                socket.emit('error', { message: 'Game is not active' });
                return;
            }

            const isPlayer1 = game.player1Id === userId;
            const isPlayer2 = game.player2Id === userId;

            if (!isPlayer1 && !isPlayer2) {
                socket.emit('error', { message: 'You are not part of this game' });
                return;
            }

            console.log(`[MOVE] Player ${userId} (${isPlayer1 ? 'Player1' : 'Player2'}) trying to move. Current turn: ${game.currentTurn}`);

            const expectedTurn = isPlayer1 ? 'x' : 'o';
            if (game.currentTurn !== expectedTurn) {
                console.log(`[MOVE] Wrong turn: expected ${expectedTurn}, current ${game.currentTurn}`);
                socket.emit('error', { message: 'Not your turn' });
                return;
            }

            if (position < 0 || position > 8 || game.board[position] !== null) {
                socket.emit('error', { message: 'Invalid move' });
                return;
            }

            const newBoard = [...game.board];
            newBoard[position] = game.currentTurn;

            await GameMove.create({
                gameId: game.id,
                playerId: userId,
                position,
                symbol: game.currentTurn
            });

            const winner = checkWinner(newBoard);
            let newStatus = game.status;
            let newResult = game.result;

            if (winner) {
                newStatus = GameStatus.FINISHED;
                if (winner === 'draw') {
                    newResult = GameResult.DRAW;
                } else if (winner === 'x') {
                    newResult = GameResult.PLAYER1_WIN;
                } else {
                    newResult = GameResult.PLAYER2_WIN;
                }

                stopGameTimer(gameId);
            }

            await game.update({
                board: newBoard,
                currentTurn: game.currentTurn === 'x' ? 'o' : 'x',
                status: newStatus,
                result: newResult,
                lastMoveTime: new Date()
            });

            const updatedGame = await Game.findByPk(gameId, {
                include: [
                    { model: User, as: 'Player1', attributes: ['username'] },
                    { model: User, as: 'Player2', attributes: ['username'] },
                    { model: GameMove, as: 'Moves', include: [{ model: User, as: 'Player', attributes: ['username'] }] }
                ]
            });

            const gameData = {
                id: updatedGame.id,
                player1Id: updatedGame.player1Id,
                player2Id: updatedGame.player2Id,
                player1Username: updatedGame.Player1?.username,
                player2Username: updatedGame.Player2?.username,
                board: updatedGame.board,
                currentTurn: updatedGame.currentTurn,
                status: updatedGame.status,
                result: updatedGame.result,
                gameDurationMinutes: updatedGame.gameDurationMinutes,
                player1RemainingTime: updatedGame.player1RemainingTime,
                player2RemainingTime: updatedGame.player2RemainingTime,
                lastMoveTime: updatedGame.lastMoveTime,
                moveHistory: updatedGame.Moves.map(move => ({
                    position: move.position,
                    symbol: move.symbol,
                    timestamp: move.createdAt,
                    playerId: move.playerId,
                    playerUsername: move.Player?.username
                }))
            };

            console.log(`[MOVE] Game state updated: Player1: ${gameData.player1RemainingTime}s, Player2: ${gameData.player2RemainingTime}s`);
            io.to(`game_${gameId}`).emit('game_state', gameData);

        } catch (error) {
            console.error('Make move error:', error);
            socket.emit('error', { message: 'Server error' });
        }
    });

    socket.on('disconnect', async () => {
        if (socket.userId) {
            connectedUsers.delete(socket.userId);

            try {
                await User.update(
                    { isOnline: false, lastSeen: new Date() },
                    { where: { id: socket.userId } }
                );

                await handlePlayerDisconnection(socket.userId);
            } catch (error) {
                console.error('Error updating user status:', error);
            }

            console.log(`User disconnected: ${socket.userId}`);
        }
    });

    socket.on('reconnect', async () => {
        if (socket.userId) {
            try {
                await User.update(
                    { isOnline: true, lastSeen: new Date() },
                    { where: { id: socket.userId } }
                );

                await handlePlayerReconnection(socket.userId);
            } catch (error) {
                console.error('Error updating user status on reconnect:', error);
            }

            console.log(`User reconnected: ${socket.userId}`);
        }
    });

    socket.on('send_invitation', async (data) => {
        try {
            const { toUserId, gameDurationMinutes } = data;
            const fromUserId = socket.userId;

            if (!fromUserId) {
                socket.emit('error', { message: 'User not authenticated' });
                return;
            }

            console.log(`[SEND] Socket.IO: Sending invitation from ${fromUserId} to ${toUserId} for ${gameDurationMinutes} minutes`);

            const fromUser = await User.findByPk(fromUserId);
            const toUser = await User.findByPk(toUserId);

            if (!toUser) {
                socket.emit('error', { message: 'User not found' });
                return;
            }

            const invitation = await Invitation.create({
                fromUserId,
                toUserId,
                gameDurationMinutes,
                status: 'pending'
            });

            const invitationData = {
                id: invitation.id,
                fromUserId,
                fromUsername: fromUser.username,
                toUserId,
                toUsername: toUser.username,
                gameDurationMinutes,
                status: invitation.status,
                createdAt: invitation.createdAt
            };

            const toUserSocket = connectedUsers.get(toUserId);
            if (toUserSocket) {
                toUserSocket.emit('invitation_received', invitationData);
                console.log(`[UPDATE] Invitation sent to user ${toUserId} via Socket.IO`);
            } else {
                console.log(`[UPDATE] User ${toUserId} not connected, invitation saved to database`);
            }

            socket.emit('invitation_sent', invitationData);

        } catch (error) {
            console.error('Socket.IO send_invitation error:', error);
            socket.emit('error', { message: 'Failed to send invitation' });
        }
    });

    socket.on('respond_invitation', async (data) => {
        try {
            const { invitationId, accept } = data;
            const userId = socket.userId;

            if (!userId) {
                socket.emit('error', { message: 'User not authenticated' });
                return;
            }

            console.log(`[RESPOND] Socket.IO: User ${userId} responding to invitation ${invitationId}: ${accept ? 'accept' : 'decline'}`);

            const invitation = await Invitation.findByPk(invitationId, {
                include: [
                    { model: User, as: 'FromUser', attributes: ['id', 'username'] },
                    { model: User, as: 'ToUser', attributes: ['id', 'username'] }
                ]
            });

            if (!invitation) {
                socket.emit('error', { message: 'Invitation not found' });
                return;
            }

            if (invitation.toUserId !== userId) {
                socket.emit('error', { message: 'Not authorized to respond to this invitation' });
                return;
            }

            if (invitation.status !== 'pending') {
                socket.emit('error', { message: 'Invitation already responded to' });
                return;
            }

            const newStatus = accept ? 'accepted' : 'declined';
            await invitation.update({ status: newStatus });

            const invitationData = {
                id: invitation.id,
                fromUserId: invitation.fromUserId,
                fromUsername: invitation.FromUser.username,
                toUserId: invitation.toUserId,
                toUsername: invitation.ToUser.username,
                gameDurationMinutes: invitation.gameDurationMinutes,
                status: newStatus,
                createdAt: invitation.createdAt
            };

            const fromUserSocket = connectedUsers.get(invitation.fromUserId);
            if (fromUserSocket) {
                fromUserSocket.emit('invitation_updated', invitationData);
            }

            socket.emit('invitation_updated', invitationData);

            if (accept) {
                console.log(`[GAME] Socket.IO: Creating game between ${invitation.fromUserId} and ${invitation.toUserId} for ${invitation.gameDurationMinutes} minutes`);

                const totalTimeInSeconds = invitation.gameDurationMinutes * 60;

                const game = await Game.create({
                    player1Id: invitation.fromUserId,
                    player2Id: invitation.toUserId,
                    status: GameStatus.ACTIVE,
                    gameDurationMinutes: invitation.gameDurationMinutes,
                    currentTurn: 'x',
                    board: Array(9).fill(null),
                    lastMoveTime: new Date(),
                    player1RemainingTime: totalTimeInSeconds,
                    player2RemainingTime: totalTimeInSeconds
                });

                console.log(`[GAME] Game created with ${totalTimeInSeconds} seconds each for players`);

                startGameTimer(game.id);

                const gameData = {
                    id: game.id,
                    player1Id: game.player1Id,
                    player2Id: game.player2Id,
                    player1Username: invitation.FromUser.username,
                    player2Username: invitation.ToUser.username,
                    board: game.board,
                    currentTurn: game.currentTurn,
                    status: game.status,
                    result: game.result,
                    gameDurationMinutes: game.gameDurationMinutes,
                    player1RemainingTime: totalTimeInSeconds,
                    player2RemainingTime: totalTimeInSeconds,
                    lastMoveTime: game.lastMoveTime,
                    moveHistory: []
                };

                if (fromUserSocket) {
                    fromUserSocket.join(`game_${game.id}`);
                    fromUserSocket.emit('game_started', gameData);
                }

                socket.join(`game_${game.id}`);
                socket.emit('game_started', gameData);

                console.log(`[GAME] Game ${game.id} started between ${invitation.FromUser.username} and ${invitation.ToUser.username}`);
            }

        } catch (error) {
            console.error('Socket.IO respond_invitation error:', error);
            socket.emit('error', { message: 'Failed to respond to invitation' });
        }
    });

    socket.on('get_invitations', async () => {
        try {
            const userId = socket.userId;

            if (!userId) {
                socket.emit('error', { message: 'User not authenticated' });
                return;
            }

            console.log(`[LIST] Socket.IO: Getting invitations for user ${userId}`);

            const invitations = await Invitation.findAll({
                where: {
                    [require('sequelize').Op.or]: [
                        { fromUserId: userId },
                        { toUserId: userId }
                    ]
                },
                include: [
                    { model: User, as: 'FromUser', attributes: ['id', 'username'] },
                    { model: User, as: 'ToUser', attributes: ['id', 'username'] }
                ],
                order: [['createdAt', 'DESC']]
            });

            const invitationsData = invitations.map(invitation => ({
                id: invitation.id,
                fromUserId: invitation.fromUserId,
                fromUsername: invitation.FromUser.username,
                toUserId: invitation.toUserId,
                toUsername: invitation.ToUser.username,
                gameDurationMinutes: invitation.gameDurationMinutes,
                status: invitation.status,
                createdAt: invitation.createdAt
            }));

            socket.emit('invitations_list', invitationsData);

        } catch (error) {
            console.error('Socket.IO get_invitations error:', error);
            socket.emit('error', { message: 'Failed to get invitations' });
        }
    });

    socket.on('heartbeat', () => {
        if (socket.userId) {
            userHeartbeats.set(socket.userId, new Date());
        }
    });
});

async function cleanupExpiredStates() {
    try {
        console.log('[CLEANUP] Cleaning up expired game states...');

        const now = new Date();

        const expiredRestartGames = await Game.findAll({
            where: {
                isLocked: true,
                lockReason: 'restart_request',
                lockExpiry: { [sequelize.Sequelize.Op.lt]: now }
            }
        });

        for (const game of expiredRestartGames) {
            await game.update({
                player1RestartRequest: null,
                player2RestartRequest: null,
                restartRequestExpiry: null,
                isLocked: false,
                lockReason: null,
                lockExpiry: null
            });
            console.log(`[CLEANUP] Cleared expired restart request for game ${game.id}`);
        }

        const expiredDisconnectGames = await Game.findAll({
            where: {
                isLocked: true,
                lockReason: 'disconnection',
                lockExpiry: { [sequelize.Sequelize.Op.lt]: now }
            }
        });

        for (const game of expiredDisconnectGames) {
            const isPlayer1Disconnected = game.disconnectedPlayerId === game.player1Id;
            const winnerResult = isPlayer1Disconnected ? GameResult.PLAYER2_WIN : GameResult.PLAYER1_WIN;

            await game.update({
                status: GameStatus.FINISHED,
                result: winnerResult,
                disconnectedPlayerId: null,
                disconnectionTime: null,
                isLocked: false,
                lockReason: null,
                lockExpiry: null
            });
            console.log(`[CLEANUP] Game ${game.id} finished due to expired disconnection timeout`);
        }

        const activeGames = await Game.findAll({
            where: {
                status: GameStatus.ACTIVE
            }
        });

        for (const game of activeGames) {
            if (!activeGameTimers.has(game.id)) {
                startGameTimer(game.id);
                console.log(`[CLEANUP] Restarted timer for active game ${game.id}`);
            }
        }

        console.log(`[CLEANUP] Cleanup completed: ${expiredRestartGames.length} restart requests, ${expiredDisconnectGames.length} disconnections, ${activeGames.length} active games`);
    } catch (error) {
        console.error('[CLEANUP] Error during cleanup:', error);
    }
}

async function startServer() {
    try {
        await initializeDatabase();

        await cleanupExpiredStates();

        setInterval(cleanupExpiredStates, 5 * 60 * 1000);

        server.listen(PORT, '0.0.0.0', () => {
            console.log(`Server running on port ${PORT}`);
            console.log(`Server accessible at:`);
            console.log(`- Local: http://localhost:${PORT}`);
            console.log(`- Network: http://172.20.10.6:${PORT}`);
        });
    } catch (error) {
        console.error('Failed to start server:', error);
        process.exit(1);
    }
}

startServer();
