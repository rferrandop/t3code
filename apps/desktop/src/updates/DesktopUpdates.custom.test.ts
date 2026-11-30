import { assert, describe, it } from "@effect/vitest";
import * as Effect from "effect/Effect";

import * as DesktopUpdates from "./DesktopUpdates.ts";
import { makeHarness } from "./updatesTestHarness.ts";

describe("DesktopUpdates in the personal fork build", () => {
    it.effect("never checks for updates", () => {
        const harness = makeHarness({ appVersion: "0.0.31-custom.20261130.g26f00df5" });

        return Effect.scoped(
            Effect.gen(function* () {
                const updates = yield* DesktopUpdates.DesktopUpdates;
                yield* updates.configure;

                const state = yield* updates.getState;
                assert.equal(state.status, "disabled");
                assert.equal(state.message, "Updates for this build come from Nix or custom/install-macos.sh.");
                yield* updates.check("menu");
                assert.equal(harness.checkCount(), 0);
            }),
        ).pipe(Effect.provide(harness.layer));
    });
});
