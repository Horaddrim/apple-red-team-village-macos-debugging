#include <stdio.h>
#include <pwd.h>

int main(int argc, char **argv)
{
    const char *name = argc > 1 ? argv[1] : "root";
    struct passwd *pw = getpwnam(name);

    if (pw == NULL) {
        fprintf(stderr, "no such user: %s\n", name);
        return 1;
    }

    printf("%s -> uid=%d gid=%d dir=%s shell=%s\n",
           pw->pw_name, pw->pw_uid, pw->pw_gid, pw->pw_dir, pw->pw_shell);
    return 0;
}
