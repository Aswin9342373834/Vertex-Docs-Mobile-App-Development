import { prisma } from "./src/lib/prisma";

async function main() {
  const user = await prisma.user.findUnique({
    where: {
      email: "aswinmuthaiya111424205006@prathyusha.edu.in"
    },
    select: {
      email: true,
      role: true,
      isActive: true,
      authProvider: true,
      lastLoginAt: true
    }
  });

  console.log(user);
}

main()
  .catch(console.error)
  .finally(() => prisma.$disconnect());
