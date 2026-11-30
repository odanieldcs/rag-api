import cors from "cors";
import express from "express";
import { errorHandler } from "./middleware/errorHandler.js";
import { documentsRouter } from "./routes/document.js";
import { healthRouter } from "./routes/healthRouter.js";
import { queryRouter } from "./routes/query.js";
import { ragRouter } from "./routes/rag.js";

// Builds the Express app only: no listen, no uploads directory, no Qdrant setup.
export function createApp() {
	const app = express();

	app.use(express.json());
	app.use(
		cors({
			origin: "*",
		}),
	);

	app.use("/health", healthRouter);
	app.use("/documents", documentsRouter);
	app.use("/query", queryRouter);
	app.use("/rag", ragRouter);
	app.use(errorHandler);

	return app;
}
