db = db.getSiblingDB("fruits_db");
db.fruits.insertMany([
  { _id: 1, name: "apples", qty: 5, rating: 3 },
  { _id: 2, name: "bananas", qty: 7, rating: 1, microsieverts: 0.1 },
  { _id: 3, name: "oranges", qty: 6, rating: 2 },
  { _id: 4, name: "avocados", qty: 3, rating: 5 }
]);
db.createUser({
  user: process.env.MONGO_APP_USER,
  pwd: process.env.MONGO_APP_PASSWORD,
  roles: [{ role: "read", db: "fruits_db" }]
});
print("Seed completed: inserted 4 documents into fruits_db.fruits and created the read-only app user");
