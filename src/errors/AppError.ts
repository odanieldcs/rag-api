export class AppError extends Error {
	constructor(
		public statusCode: number,
		public message: string,
		public isOperational: boolean = true,
		public details?: any,
	) {
		super(message);
		Object.setPrototypeOf(this, new.target.prototype);
	}
}
