import { Field } from "../club/shared";
import {
	activities, practices, type Activity,
} from "../club/activities";
import { cycling } from "./model";

export function Practice({
	activity,
	change,
	all = false,
	disabled = false,
}: {
	activity: Activity;
	change: (a: Activity) => void;
	all?: boolean;
	disabled?: boolean;
}) {
	return (
		<Field name="Pratique">
			<select disabled={disabled} value={activity} onChange={e => change(e.currentTarget.value as Activity)}>
				{ (all ? activities : cycling).map(id =>
					<option key={id} value={id}>
						{ practices[id] }
					</option>) }
			</select>
		</Field>
	);
}

export function Bar({
	done, target, label,
}: {
	done: number;
	target: number;
	label: string
}) {
	const pc = Math.min(100, Math.max(0, Math.round(done / target * 100)));
	return (
		<div
			className="rounded-full bg-surface-1/35 overflow-hidden h-2"
			role="progressbar"
			aria-label={label}
			aria-valuenow={pc}
		>
			<div className="h-full bg-teal rounded-full" style={{ width: `${pc}%` }} />
		</div>
	);
}
