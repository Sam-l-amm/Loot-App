import app from "./app.js";
import { connectDb } from "./db.js";

await connectDb();
app.listen(process.env.PORT || 3000, () =>
  console.log(`API running on http://localhost:${process.env.PORT || 3000}`)
);