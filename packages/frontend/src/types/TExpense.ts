/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
export interface TExpense {
	id: number;
	name: string;
	description?: string;
	date: Date;
	amount: number;
	split?: ExpenseSplit;
	proof?: string;
}

export type SplitMode = "budget" | "individual" | "equal" | "custom";

export interface ExpenseSplit {
	service?: number | null;
	mode: SplitMode;
	payer?: number;
	shares?: {
		user: number;
		amount: number;
	}[];
}

export type Transfer = {
	from: number;
	to: number;
	amount: number
};
export type Payment = Transfer & {
	id: number;
	at: number;
	received?: number | null
};
export type Benefit = {
	id: number;
	day: number;
	date: string;
	name: string;
	kind: string;
	users: number[]
};

export interface ExpenseStatement {
	net?: number;
	benefits?: Benefit[];
	suggestions?: Transfer[];
	payments?: Payment[];
	me: number;
	manager: boolean;
	members: {
		id: number;
		name: string;
		active: boolean;
	}[];
	transfers: Transfer[];
	entries: {
		id: number;
		name: string;
		paid: number;
		share: number;
	}[];
	paid: number;
	share: number;
}
