# Contributing

Thanks for your interest in contributing! Here is how you can help.

## Reporting Bugs

Check the existing issues first. If the bug hasn't been reported yet, open a new issue with:

- a clear, descriptive title
- the environment, e.g. `node-dev`, and your operating system
- the steps to reproduce the bug
- what you expected and what happened instead
- error messages, logs or screenshots, if there are any

## Suggesting Features

If you have an idea for a new feature or improvement, open an issue to discuss it first. Describe the problem you are trying to solve and how your idea would help.

## Submitting Pull Requests

1. **Fork** the repository and create a new branch from `main` (e.g., `git checkout -b fix/your-issue-name`).
2. **Make your changes** and keep them focused on a single bug or feature.
3. **Test your code**: run `./project.sh start` and `./project.sh clean` in the environments you changed, and `shellcheck */project.sh`.
4. **Commit your changes** with a clear message that follows [Conventional Commits](https://www.conventionalcommits.org/), e.g. `fix: keep the ports of docker-compose.yml`.
5. **Open a Pull Request** against the `main` branch and briefly explain what you changed and why.

## Code Style

Follow the style of the existing scripts, and update the comments and the `README.md` files when you change how something works.

