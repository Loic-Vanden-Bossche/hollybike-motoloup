import { expect, test } from "bun:test";
import statements from "./public/.well-known/assetlinks.json";

test("the public association grants links only to HollyBike signed by Google Play", () => {
	expect(statements).toEqual([{
		relation: ["delegate_permission/common.handle_all_urls"],
		target: {
			namespace: "android_app",
			package_name: "com.hollybike.hollybike",
			sha256_cert_fingerprints: [
				"27:5D:53:9B:EB:B6:B9:A6:A8:47:25:8A:7F:B5:9E:D5:AE:92:4F:1D:9B:5F:62:1F:33:B2:21:6B:A2:E1:D0:39",
			],
		},
	}]);
});
