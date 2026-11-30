import { useGT } from "gt-react-native";
import type { ServerSettingsPatch } from "@t3tools/contracts";
import { useEffect, useEffectEvent, useRef } from "react";
import { View } from "react-native";

import { AppText as Text, AppTextInput } from "../../../components/ui/AppText";

export function DefaultBaseBranchSettings(props: {
  /** Null when the selected targets differ. */
  value: string | null;
  disabled: boolean;
  onChange: (patch: ServerSettingsPatch) => void;
}) {
  const gt = useGT();
  // Save on exit too: Android Back hides the keyboard without ending editing.
  const draft = useRef<{ text: string; over: string | null } | null>(null);
  const save = () => {
    const current = draft.current;
    draft.current = null;
    // Drop a draft typed over an older saved value: the updated value has already remounted the input.
    if (current === null || current.over !== props.value) return;
    const value = current.text.trim();
    if (props.value === null || value !== props.value)
      props.onChange({ defaultWorktreeBaseBranch: value });
  };
  const saveOnUnmount = useEffectEvent(save);
  // oxlint-disable-next-line t3code/no-unreasoned-state-sync -- saves an unsent base branch draft to server settings when the section unmounts
  useEffect(() => () => saveOnUnmount(), []);
  return (
    <View className="gap-2 px-4 py-3">
      <Text className="text-sm text-foreground-muted">
        {gt(
          "The branch new worktree threads start from. Leave empty to use the repository's default branch, which is also used when a repository has no branch of this name.",
        )}
      </Text>
      <AppTextInput
        key={props.value}
        accessibilityLabel={gt("Default base branch")}
        onChangeText={(text) => {
          draft.current = { text, over: props.value };
        }}
        defaultValue={props.value ?? ""}
        placeholder={props.value === null ? gt("Mixed") : gt("Repository default")}
        editable={!props.disabled}
        autoCapitalize="none"
        autoCorrect={false}
        className="min-h-10 rounded-xl px-3 py-2 text-base text-foreground"
        onEndEditing={save}
      />
    </View>
  );
}
