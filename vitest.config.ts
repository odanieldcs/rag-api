import os from "node:os";
import path from "node:path";
import { defineConfig } from "vitest/config";

export default defineConfig({
	test: {
		include: ["src/**/*.test.ts"],
		// restore every vi.spyOn after each test, so no file has to do it by hand
		restoreMocks: true,
		// src/config.ts reads process.env when it is imported and throws without
		// the API keys, and the SDK clients are built from it at import time too.
		// Every test that loads the app needs these values. dotenv never overrides
		// existing variables, so the tests never read the real keys from .env.
		// Uploads go to a temporary directory, which multer creates when needed.
		env: {
			OPENAI_API_KEY: "test-openai-key",
			QDRANT_API_KEY: "test-qdrant-key",
			UPLOADS_DIRECTORY: path.join(os.tmpdir(), "rag-api-test-uploads"),
		},
		coverage: {
			// also report source files that no test imports
			include: ["src/**/*.ts"],
		},
	},
});
