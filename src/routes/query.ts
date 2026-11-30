import { Router } from "express";
import { validateBody } from "../middleware/validateBody.js";
import { type QueryInput, querySchema } from "../schemas/index.js";
import { searchDocuments } from "../services/query.js";

export const queryRouter = Router();

queryRouter.post("/", validateBody(querySchema), async (req, res) => {
	try {
		const { question, topK } = req.body as QueryInput;
		const result = await searchDocuments({ question, topK });

		res.json(result);
	} catch (error) {
		console.error("Error processing query:", error);
		res.status(500).json({ error: "Internal Server Error" });
	}
});
