import express from "express"
import mongoose from "mongoose"
import cors from "cors"
import dotenv from "dotenv"

import client from "prom-client"

import userRouter from "./routes/userRoute.js"
import taskRouter from "./routes/taskRoute.js"
import forgotPasswordRouter from "./routes/forgotPassword.js"

//app config
dotenv.config()
const app = express()
const port = process.env.PORT || 8000
mongoose.set('strictQuery', true);

const metricsRegister = new client.Registry()
client.collectDefaultMetrics({ register: metricsRegister })
const appUp = new client.Gauge({
    name: "app_up",
    help: "1 when the API process is serving requests",
    registers: [metricsRegister],
})
appUp.set(1)

//middlewares
app.use(express.json())
app.use(cors())

app.get("/health", (req, res) => {
    const dbConnected = mongoose.connection.readyState === 1
    if (!dbConnected) {
        return res.status(503).json({ status: "unavailable", database: "disconnected" })
    }
    res.status(200).json({ status: "ok", database: "connected" })
})

app.get("/metrics", async (req, res) => {
    res.set("Content-Type", metricsRegister.contentType)
    res.end(await metricsRegister.metrics())
})

//db config
mongoose.connect(process.env.MONGO_URI, {
    useNewUrlParser: true,
}, (err) => {
    if (err) {
        console.log(err)
    } else {
        console.log("DB Connected")
    }
})

//api endpoints
app.use("/api/user", userRouter)
app.use("/api/task", taskRouter)
app.use("/api/forgotPassword", forgotPasswordRouter)

//listen
app.listen(port, () => console.log(`Listening on localhost:${port}`))