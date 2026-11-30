import { ChatOpenAI, OpenAIEmbeddings } from "@langchain/openai";
import { config } from "../config.js";

export const embeddings = new OpenAIEmbeddings({
	apiKey: config.openai.apiKey,
	model: "text-embedding-3-small",
	maxRetries: 2,
	timeout: 10000,
});

export const llm = new ChatOpenAI({
	apiKey: config.openai.apiKey,
	model: "gpt-4o-mini", // model balanced for cost and performance
	temperature: 0,
	maxRetries: 2,
	timeout: 30000,
});
