import type { Project } from '../Wire'

export interface TaskStudio {
  key: string
  origin: string
}

// Match Android filterProjectScopes without joining separate fields across a word boundary.
function taskSearchText(text: string): string {
  return text.toLowerCase().replace(/[‘’]/g, "'")
    .replace(/ß/g, 'ss').replace(/ł/g, 'l').replace(/ø/g, 'o').replace(/æ/g, 'ae')
    .replace(/œ/g, 'oe').replace(/[đð]/g, 'd').replace(/þ/g, 'th').replace(/ħ/g, 'h')
    .replace(/ı/g, 'i').replace(/ĸ/g, 'q').replace(/ŋ/g, 'n').replace(/ŧ/g, 't')
    .replace(/ŀ/g, 'l').replace(/ŉ/g, 'n').normalize('NFKD').replace(/[\u0300-\u036f]/g, '')
}

export function taskProjects(projects: Project[], search: string): Project[] {
  const query = taskSearchText(search.trim())
  return projects.filter((project: Project) => {
    if (project.archivedAt || !project.id) return false
    return !query || taskSearchText(project.title).includes(query) ||
      taskSearchText(project.workspaceRoot || '').includes(query)
  })
}

export function taskStudioName(studios: TaskStudio[], studio: TaskStudio): string {
  const matches = studios.filter((row: TaskStudio) => row.origin === studio.origin)
  if (matches.length < 2) return studio.origin
  return studio.origin + ' · ' + (matches.findIndex((row: TaskStudio) => row.key === studio.key) + 1)
}
