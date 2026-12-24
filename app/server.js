const express = require("express");
const { MongoClient } = require("mongodb");
const os = require("os");

const app = express();
const PORT = process.env.PORT || 3000;
const MONGO_URI = process.env.MONGO_URI || "mongodb://mongo:27017";
const DB_NAME = process.env.DB_NAME || "fruits_db";

const client = new MongoClient(MONGO_URI, { serverSelectionTimeoutMS: 2000 });

app.get("/health", (req, res) => {
  res.status(200).send("OK");
});

app.get("/ready", async (req, res) => {
  try {
    await client.db(DB_NAME).command({ ping: 1 });
    res.status(200).send("READY");
  } catch (err) {
    console.error("Readiness check failed:", err.message);
    res.status(503).send("Database unavailable");
  }
});

app.get("/", async (req, res) => {
  try {
    const db = client.db(DB_NAME);
    const applesDoc = await db.collection("fruits").findOne({ name: "apples" });
    if (!applesDoc) {
      console.error(`No "apples" document in ${DB_NAME}.fruits`);
      return res.status(500).send("Apples record not found in database");
    }
    const applesQty = applesDoc.qty;
    const hostname = os.hostname();

    res.send(`
      <!DOCTYPE html>
      <html lang="en">
      <head>
        <meta charset="UTF-8" />
        <title>Hello World - Apples</title>
        <style>
          body { font-family: Arial, sans-serif; text-align: center; margin-top: 80px; background: #f7f9fc; }
          .card { display: inline-block; background: #fff; padding: 40px 60px; border-radius: 12px; box-shadow: 0 4px 12px rgba(0,0,0,0.1); }
          h1 { color: #2c3e50; }
          .count { font-size: 28px; color: #c0392b; font-weight: bold; }
          .meta { margin-top: 20px; font-size: 13px; color: #7f8c8d; }
        </style>
      </head>
      <body>
        <div class="card">
          <h1>Hello World! 🍎</h1>
          <p class="count">Number of apples in DB: ${applesQty}</p>
          <p class="meta">Served by container: <strong>${hostname}</strong></p>
        </div>
      </body>
      </html>
    `);
  } catch (err) {
    console.error("Database error:", err);
    res.status(503).send("Error connecting to database");
  }
});

async function start() {
  try {
    await client.connect();
    console.log("Connected to MongoDB, database", DB_NAME);
    const server = app.listen(PORT, () => {
      console.log(`Server running on port ${PORT}`);
    });

    const shutdown = () => {
      server.close(async () => {
        await client.close();
        process.exit(0);
      });
    };
    process.on("SIGTERM", shutdown);
    process.on("SIGINT", shutdown);
  } catch (err) {
    console.error("Failed to start server:", err);
    process.exit(1);
  }
}

start();
