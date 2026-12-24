const express = require("express");
const { MongoClient } = require("mongodb");
const os = require("os");

const app = express();
const PORT = process.env.PORT || 3000;
const MONGO_URI = process.env.MONGO_URI || "mongodb://mongo:27017";
const DB_NAME = process.env.DB_NAME || "fruits_db";

const client = new MongoClient(MONGO_URI);

app.get("/health", (req, res) => {
  res.status(200).send("OK");
});

app.get("/", async (req, res) => {
  try {
    const db = client.db(DB_NAME);
    const applesDoc = await db.collection("fruits").findOne({ name: "apples" });
    const applesQty = applesDoc ? applesDoc.qty : 0;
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
    res.status(500).send("Error connecting to database");
  }
});

async function start() {
  try {
    await client.connect();
    console.log("Connected to MongoDB at", MONGO_URI);
    app.listen(PORT, () => {
      console.log(`Server running on port ${PORT}`);
    });
  } catch (err) {
    console.error("Failed to start server:", err);
    process.exit(1);
  }
}

start();