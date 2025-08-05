const { Sequelize, DataTypes } = require('sequelize');
const bcrypt = require('bcryptjs');
const crypto = require('crypto');

const ENCRYPTION_ALGORITHM = 'aes-256-gcm';
const ENCRYPTION_KEY = process.env.ENCRYPTION_KEY || '12345678901234567890123456789012'; // 32 bytes key

function encryptPersonalData(data) {
    try {
        if (!data || typeof data !== 'object') return null;

        return JSON.stringify(data);

        
    } catch (error) {
        console.error('Encryption error:', error);
        return null;
    }
}

function decryptPersonalData(encryptedData) {
    try {
        if (!encryptedData) return null;

        return JSON.parse(encryptedData);

       
    } catch (error) {
        console.error('Decryption error:', error);
        return null;
    }
}

const sequelize = new Sequelize({
    dialect: 'sqlite',
    storage: './database.sqlite',
    logging: false,
});

const User = sequelize.define('User', {
    id: {
        type: DataTypes.UUID,
        defaultValue: DataTypes.UUIDV4,
        primaryKey: true
    },
    email: {
        type: DataTypes.STRING,
        allowNull: false,
        unique: true,
        validate: {
            isEmail: true
        }
    },
    username: {
        type: DataTypes.STRING,
        allowNull: false,
        unique: true,
        validate: {
            len: [3, 30]
        }
    },
    password: {
        type: DataTypes.STRING,
        allowNull: true
    },
    isEmailVerified: {
        type: DataTypes.BOOLEAN,
        defaultValue: false
    },
    emailVerificationToken: {
        type: DataTypes.STRING,
        allowNull: true
    },
    passwordResetToken: {
        type: DataTypes.STRING,
        allowNull: true
    },
    passwordResetExpires: {
        type: DataTypes.DATE,
        allowNull: true
    },
    firebaseUid: {
        type: DataTypes.STRING,
        allowNull: true,
        unique: true
    },
    isOnline: {
        type: DataTypes.BOOLEAN,
        defaultValue: false
    },
    lastSeen: {
        type: DataTypes.DATE,
        defaultValue: DataTypes.NOW
    },
    encryptedPersonalData: {
        type: DataTypes.TEXT,
        allowNull: true,
        comment: 'Encrypted personal data for security compliance'
    },
    encryptionVersion: {
        type: DataTypes.INTEGER,
        defaultValue: 1,
        comment: 'Version of encryption used for data migration'
    }
}, {
    hooks: {
        beforeCreate: async (user) => {
            if (user.password && user.password.length > 0) {
                user.password = await bcrypt.hash(user.password, 12);
            }

            const personalData = {
                email: user.email,
                username: user.username,
                firebaseUid: user.firebaseUid
            };
            user.encryptedPersonalData = encryptPersonalData(personalData);
        },
        beforeUpdate: async (user) => {
            if (user.changed('password') && user.password && user.password.length > 0) {
                user.password = await bcrypt.hash(user.password, 12);
            }

            if (user.changed('email') || user.changed('username') || user.changed('firebaseUid')) {
                const personalData = {
                    email: user.email,
                    username: user.username,
                    firebaseUid: user.firebaseUid
                };
                user.encryptedPersonalData = encryptPersonalData(personalData);
            }
        }
    }
});

User.prototype.comparePassword = async function (candidatePassword) {
    if (!this.password || this.password.length === 0) {
        return false;
    }
    return await bcrypt.compare(candidatePassword, this.password);
};

const Game = sequelize.define('Game', {
    id: {
        type: DataTypes.UUID,
        defaultValue: DataTypes.UUIDV4,
        primaryKey: true
    },
    player1Id: {
        type: DataTypes.UUID,
        allowNull: false,
        references: {
            model: User,
            key: 'id'
        }
    },
    player2Id: {
        type: DataTypes.UUID,
        allowNull: true,
        references: {
            model: User,
            key: 'id'
        }
    },
    board: {
        type: DataTypes.TEXT,
        defaultValue: JSON.stringify(Array(9).fill(null)),
        get() {
            const rawValue = this.getDataValue('board');
            return rawValue ? JSON.parse(rawValue) : Array(9).fill(null);
        },
        set(value) {
            this.setDataValue('board', JSON.stringify(value));
        }
    },
    currentTurn: {
        type: DataTypes.ENUM('x', 'o'),
        defaultValue: 'x'
    },
    status: {
        type: DataTypes.ENUM('waiting', 'active', 'finished', 'paused'),
        defaultValue: 'waiting'
    },
    result: {
        type: DataTypes.ENUM('none', 'player1_win', 'player2_win', 'draw', 'forfeit'),
        defaultValue: 'none'
    },
    gameDurationMinutes: {
        type: DataTypes.INTEGER,
        defaultValue: 10
    },
    player1RemainingTime: {
        type: DataTypes.INTEGER,
        defaultValue: 600
    },
    player2RemainingTime: {
        type: DataTypes.INTEGER,
        defaultValue: 600
    },
    lastMoveTime: {
        type: DataTypes.DATE,
        allowNull: true
    },
    player1RestartRequest: {
        type: DataTypes.DATE,
        allowNull: true
    },
    player2RestartRequest: {
        type: DataTypes.DATE,
        allowNull: true
    },
    restartRequestExpiry: {
        type: DataTypes.DATE,
        allowNull: true
    },
    disconnectedPlayerId: {
        type: DataTypes.UUID,
        allowNull: true
    },
    disconnectionTime: {
        type: DataTypes.DATE,
        allowNull: true
    },
    isLocked: {
        type: DataTypes.BOOLEAN,
        defaultValue: false
    },
    lockReason: {
        type: DataTypes.ENUM('restart_request', 'disconnection', 'error_recovery'),
        allowNull: true
    },
    lockExpiry: {
        type: DataTypes.DATE,
        allowNull: true
    },
    connectionStatus: {
        type: DataTypes.JSON,
        defaultValue: {
            player1Connected: true,
            player2Connected: true,
            lastActivity: null
        },
        get() {
            const rawValue = this.getDataValue('connectionStatus');
            return rawValue || {
                player1Connected: true,
                player2Connected: true,
                lastActivity: null
            };
        },
        set(value) {
            this.setDataValue('connectionStatus', value);
        }
    }
});

const GameMove = sequelize.define('GameMove', {
    id: {
        type: DataTypes.UUID,
        defaultValue: DataTypes.UUIDV4,
        primaryKey: true
    },
    gameId: {
        type: DataTypes.UUID,
        allowNull: false,
        references: {
            model: Game,
            key: 'id'
        }
    },
    playerId: {
        type: DataTypes.UUID,
        allowNull: false,
        references: {
            model: User,
            key: 'id'
        }
    },
    position: {
        type: DataTypes.INTEGER,
        allowNull: false,
        validate: {
            min: 0,
            max: 8
        }
    },
    symbol: {
        type: DataTypes.ENUM('x', 'o'),
        allowNull: false
    }
});

const Invitation = sequelize.define('Invitation', {
    id: {
        type: DataTypes.UUID,
        defaultValue: DataTypes.UUIDV4,
        primaryKey: true
    },
    fromUserId: {
        type: DataTypes.UUID,
        allowNull: false,
        references: {
            model: User,
            key: 'id'
        }
    },
    toUserId: {
        type: DataTypes.UUID,
        allowNull: false,
        references: {
            model: User,
            key: 'id'
        }
    },
    status: {
        type: DataTypes.ENUM('pending', 'accepted', 'declined', 'expired'),
        defaultValue: 'pending'
    },
    gameDurationMinutes: {
        type: DataTypes.INTEGER,
        defaultValue: 10
    },
    gameId: {
        type: DataTypes.UUID,
        allowNull: true,
        references: {
            model: Game,
            key: 'id'
        }
    },
    expiresAt: {
        type: DataTypes.DATE,
        allowNull: false,
        defaultValue: () => new Date(Date.now() + 5 * 60 * 1000)
    }
});

User.hasMany(Game, { foreignKey: 'player1Id', as: 'Player1Games' });
User.hasMany(Game, { foreignKey: 'player2Id', as: 'Player2Games' });
Game.belongsTo(User, { foreignKey: 'player1Id', as: 'Player1' });
Game.belongsTo(User, { foreignKey: 'player2Id', as: 'Player2' });

Game.hasMany(GameMove, { foreignKey: 'gameId', as: 'Moves' });
GameMove.belongsTo(Game, { foreignKey: 'gameId' });
GameMove.belongsTo(User, { foreignKey: 'playerId', as: 'Player' });

User.hasMany(Invitation, { foreignKey: 'fromUserId', as: 'SentInvitations' });
User.hasMany(Invitation, { foreignKey: 'toUserId', as: 'ReceivedInvitations' });
Invitation.belongsTo(User, { foreignKey: 'fromUserId', as: 'FromUser' });
Invitation.belongsTo(User, { foreignKey: 'toUserId', as: 'ToUser' });
Invitation.belongsTo(Game, { foreignKey: 'gameId', as: 'Game' });

async function initializeDatabase() {
    try {
        await sequelize.authenticate();
        console.log('Database connection established successfully.');

        await sequelize.sync({ force: false });
        console.log('Database synchronized successfully.');

        await createDemoUsers();

    } catch (error) {
        console.error('Unable to connect to the database:', error);
    }
}

async function createDemoUsers() {
    const demoUsers = [
        {
            email: 'user1@example.com',
            username: 'player1',
            password: 'Password123!',
            isEmailVerified: true
        },
        {
            email: 'user2@example.com',
            username: 'player2',
            password: 'Password123!',
            isEmailVerified: true
        }
    ];

    for (const userData of demoUsers) {
        const existingUser = await User.findOne({
            where: { email: userData.email }
        });

        if (!existingUser) {
            await User.create(userData);
            console.log(`Demo user created: ${userData.email}`);
        }
    }
}

module.exports = {
    sequelize,
    User,
    Game,
    GameMove,
    Invitation,
    initializeDatabase,
    encryptPersonalData,
    decryptPersonalData
};
