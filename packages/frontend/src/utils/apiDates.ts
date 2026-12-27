// A date can also be the literal value of a title, a profile field or a note.
const textFields = new Set([
	"about",
	"author",
	"body",
	"brand",
	"description",
	"destination",
	"label",
	"model",
	"name",
	"note",
	"role",
	"tagline",
	"title",
	"username",
]);

const isoDate = /^\d{4}-\d{2}-\d{2}$/;
const isoInstant = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,9})?(Z|[+-]\d{2}:\d{2})$/i;

export function reviveApiValue(key: string, value: unknown) {
	if (typeof value === "string" && !textFields.has(key) && (isoInstant.test(value) || isoDate.test(value))) {
		return new Date(value);
	}
	return value;
}
