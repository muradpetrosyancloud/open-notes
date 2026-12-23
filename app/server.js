const express = require("express");
const { Pool } = require("pg");
const crypto = require("crypto");
const path = require("path");

const app = express();

if (!process.env.DATABASE_URL) {
    throw new Error("DATABASE_URL is required");
}

const pool = new Pool({
    connectionString: process.env.DATABASE_URL
});

app.use(express.json({ limit: "4kb" }));
app.use(express.static(path.join(__dirname, "public")));

app.get("/api/health", async (req, res) => {
    await pool.query("SELECT 1");
    res.json({ status: "healthy" });
});

// Identify anonymous users through a browser cookie.
app.use("/api/notes", (req, res, next) => {
    res.set("Cache-Control", "no-store");

    let token = req.headers.cookie
        ?.match(/(?:^|;\s*)owner=([a-f0-9]{64})(?:;|$)/)?.[1];

    if (!token) {
        token = crypto.randomBytes(32).toString("hex");

        res.cookie("owner", token, {
            httpOnly: true,
            sameSite: "strict",
            secure: process.env.COOKIE_SECURE === "true",
            maxAge: 365 * 24 * 60 * 60 * 1000
        });
    }

    req.owner = crypto
        .createHash("sha256")
        .update(token)
        .digest("hex");

    next();
});

// Retrieve notes.
app.get("/api/notes", async (req, res) => {
    const result = await pool.query(
        `SELECT id, content, created_at,
         (owner_hash = $1) AS mine
         FROM notes
         ORDER BY created_at DESC
         LIMIT 100`,
        [req.owner]
    );

    res.json(result.rows);
});

// Create a note.
app.post("/api/notes", async (req, res) => {
    const content = req.body?.content;

    if (
        typeof content !== "string" ||
        !content.trim() ||
        content.length > 500
    ) {
        return res.status(400).json({
            error: "Note must contain 1–500 characters"
        });
    }

    await pool.query(
        `INSERT INTO notes (content, owner_hash)
         VALUES ($1, $2)`,
        [content.trim(), req.owner]
    );

    res.status(201).json({ success: true });
});

// Delete only your own notes.
app.delete("/api/notes/:id", async (req, res) => {
    const id = Number(req.params.id);

    if (!Number.isInteger(id) || id < 1 || id > 2147483647) {
        return res.status(400).json({ error: "Invalid ID" });
    }

    const result = await pool.query(
        `DELETE FROM notes
         WHERE id = $1 AND owner_hash = $2`,
        [id, req.owner]
    );

    if (result.rowCount === 0) {
        return res.status(404).json({
            error: "Note not found"
        });
    }

    res.json({ success: true });
});

app.use((err, req, res, next) => {
    console.error(err);
    res.status(500).json({ error: "Internal server error" });
});

// Initialize database and start the server.
async function start() {
    await pool.query(`
        CREATE TABLE IF NOT EXISTS notes (
            id SERIAL PRIMARY KEY,
            content TEXT NOT NULL,
            owner_hash TEXT NOT NULL,
            created_at TIMESTAMPTZ DEFAULT NOW()
        )
    `);

    app.listen(3000, "0.0.0.0", () => {
        console.log("Open Notes running on port 3000");
    });
}

start().catch(err => {
    console.error(err);
    process.exit(1);
});