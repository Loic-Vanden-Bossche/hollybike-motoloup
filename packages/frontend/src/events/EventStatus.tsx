import {
	EEventStatus, EEventStatusToString,
} from "../types/EEventStatus.ts";

export function EventStatus({ status }: { status: EEventStatus }) {
	return <span className={"ride-status"} data-status={status}>{ EEventStatusToString(status) }</span>;
}
