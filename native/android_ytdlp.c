#include <Python.h>
#include <unistd.h>
#include <signal.h>
#include <sys/prctl.h>

int main(int argc, char **argv) {
  // Only one process may write an episode checkpoint after a service restart.
  const pid_t parent = getppid();
  if (parent == 1 || prctl(PR_SET_PDEATHSIG, SIGKILL) || getppid() != parent)
    return 1;
  // Core captures stderr in the episode's job log. Include yt-dlp's progress
  // templates, which are written to stdout.
  if (dup2(STDERR_FILENO, STDOUT_FILENO) == -1) return 1;
  return Py_BytesMain(argc, argv);
}
