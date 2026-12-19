/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
export interface TExpense {
	id: number,
	name: string,
	description?: string,
	date: Date,
	amount: number,
	split?: ExpenseSplit,
	proof?: string
}

export type SplitMode = "budget" | "individual" | "equal" | "custom";

export interface ExpenseSplit {
	mode: SplitMode,
	payer?: number,
	shares?: {
		user: number,
		amount: number
	}[]
}

export interface ExpenseStatement {
	me: number,
	manager: boolean,
	members: {
		id: number,
		name: string,
		active: boolean
	}[],
	transfers: {
		from: number,
		to: number,
		amount: number
	}[],
	entries: {
		id: number,
		name: string,
		paid: number,
		share: number
	}[],
	paid: number,
	share: number
}
