import fs from "node:fs";
import { createApp } from "./app.js";
import { config } from "./config.js";
import { initQdrantCollection } from "./services/qdrant.js";

const app = createApp();

// ensure the uploads directory exists, create if it doesn't
if (!fs.existsSync(config.uploads.directory)) {
	fs.mkdirSync(config.uploads.directory);
}

async function start() {
	try {
		await initQdrantCollection();

		app.listen(config.server.port, (error) => {
			if (error) {
				console.error("✕ Error starting server:", error.message);
				process.exit(1);
			}

			console.log(`✔︎ Server is running on port ${config.server.port}`);
		});
	} catch (error) {
		console.error("✕ Error starting server:", error);
		process.exit(1);
	}
}

start();
