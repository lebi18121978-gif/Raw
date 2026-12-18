import express from "express";
import fs from "fs";
import path from "path";

const app = express();
const PORT = process.env.PORT || 3000;

const FILE_PATH = path.join(process.cwd(), "RealityGUI.lua");

app.disable("x-powered-by");

app.get("/", (req, res) => {
res.type("text/plain").send("Reality Raw Server Online");
});

app.get("/raw", (req, res) => {
if (!fs.existsSync(FILE_PATH)) {
return res.status(404).type("text/plain").send("RealityGUI.lua not found");
}

res.set({
    "Content-Type": "text/plain; charset=utf-8",
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff"
});

res.sendFile(FILE_PATH);

});

app.listen(PORT, "0.0.0.0", () => {
console.log("Reality Raw Server running on port ${PORT}");
});
