import("core.project.project")
import("core.project.config")

config.load()
print(path.absolute(project.target("tree_clone"):targetfile()))
