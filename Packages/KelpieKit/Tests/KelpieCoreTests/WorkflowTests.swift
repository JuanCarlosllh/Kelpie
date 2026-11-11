import KelpieCore
import Testing

struct WorkflowTests {
    @Test func theNameIsTheFolderAndTheDescriptionComesFromTheFrontMatter() {
        let skill = "---\nname: review-loop\ndescription: Plan, work and review, with an approval after the plan.\n---\n\n# Body\n"

        #expect(Workflow(folder: "review-loop", skill: skill) == Workflow(
            name: "review-loop", description: "Plan, work and review, with an approval after the plan.",
        ))
    }

    /// Claude Code names a plugin's skill by its folder, so the orchestrator invokes the folder's name.
    @Test func aNameInTheFrontMatterDoesNotRenameTheWorkflow() {
        #expect(Workflow(folder: "dir-a", skill: "---\nname: other\ndescription: d\n---\n").name == "dir-a")
    }

    @Test(arguments: [
        ("---\ndescription: \"Quoted: with a colon\"\n---\n", "Quoted: with a colon"),
        ("---\ndescription: 'It''s quoted'\n---\n", "It's quoted"),
        ("---\ndescription: >\n  Folded across\n  two lines.\nname: x\n---\n", "Folded across two lines."),
        ("---\ndescription: |\n  First line\n  second line\n---\n", "First line\nsecond line"),
        ("---\ndescription: Plain that\n  continues here\n---\n", "Plain that continues here"),
        ("\u{FEFF}---\r\ndescription: Windows lines\r\n---\r\n", "Windows lines"),
    ])
    func theDescriptionReadsTheYAMLForms(skill: String, expected: String) {
        #expect(Workflow(folder: "x", skill: skill).description == expected)
    }

    @Test(arguments: [
        "No front matter, only a body.\ndescription: not this one\n",
        "---\nname: x\n---\ndescription: in the body\n",
        "---\ndescription: never closed\n",
        "---\ndescription:\n---\n",
        "---\ndescription: \"\"\n---\n",
        "",
    ])
    func aMissingOrBrokenDescriptionIsLeftOut(skill: String) {
        #expect(Workflow(folder: "x", skill: skill) == Workflow(name: "x", description: nil))
    }
}
