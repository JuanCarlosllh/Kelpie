/// A resumed orchestrator runs no `kelpie wait`, and an idle one would start none until someone writes to it.
public enum OrchestratorResume {
    /// It opens with a tag, so the conversation leaves it out as the harness's, not the user's.
    public static let prompt = """
    <kelpie-resumed>Kelpie resumed your session after it ended, so no kelpie wait runs. Load the kelpie skill, start kelpie wait \
    with run_in_background on the Bash tool, then run kelpie worker list and move on every worker that is done and waits for its \
    next step. Write to the user only if one of them needs the user.</kelpie-resumed>
    """
}
