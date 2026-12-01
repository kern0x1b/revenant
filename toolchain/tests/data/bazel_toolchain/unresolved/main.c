// A function of iOS 8's Security, which iOS 6.1.3 does not export and no Backport provides. It is declared here
// without its availability, so the import is not weak.
extern const void *SecAccessControlCreateWithFlags(const void *allocator, const void *protection, unsigned long flags,
                                                   void *error);

int main(void)
{
    return SecAccessControlCreateWithFlags(0, 0, 0, 0) == 0;
}
