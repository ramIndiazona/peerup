// import { Injectable } from '@nestjs/common';
// import { PrismaService } from '../prisma/prisma.service';
// import { notFound } from '../common/errors/api.exception';

// @Injectable()
// export class AICharactersService {
//   constructor(private readonly prisma: PrismaService) { }

//   async list(includePremium: boolean) {
//     return this.prisma.aICharacter.findMany({
//       where: includePremium ? {} : { isActive: true, isPremium: false },
//       orderBy: [{ isPremium: 'asc' }, { name: 'asc' }],
//       select: {
//         id: true,
//         name: true,
//         description: true,
//         avatar: true,
//         difficulty: true,
//         scenario: true,
//         isPremium: true,
//         isActive: true,
//       },
//     });
//   }

//   async getActive(id: string) {
//     const character = await this.prisma.aICharacter.findFirst({
//       where: { id, isActive: true },
//       include: { sessions: false },
//     });
//     if (!character) throw notFound('CHARACTER_NOT_FOUND', 'AI character not found');
//     return character;
//   }



//   async scenarios(): Promise<string[]> {
//     return [
//       'daily',
//       'interview',
//       'travel',
//       'business',
//       'technology',
//       'education',
//       'shopping',
//       'restaurant',
//       'smalltalk',
//       'publicspeaking',
//     ];
//   }
// }

import { Injectable } from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service';

import { notFound } from '../common/errors/api.exception';

import { SubscriptionPlan } from '@prisma/client';

import { UsageService } from '../subscriptions/usage.service';

@Injectable()
export class AICharactersService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly usage: UsageService,
  ) { }

  async list({ userId }: { userId?: string } = {}) {
    const characters = await this.prisma.aICharacter.findMany({
      orderBy:
        [
          { isPremium: 'asc' },
          { name: 'asc' },
        ],

      select: {
        id: true,
        name: true,
        description: true,
        avatar: true,
        difficulty: true,
        scenario: true,
        isPremium: true,
        isActive: true,
      },
    });

    if (userId) {
      const plan = await this.usage.getPlan(userId);
      if (plan !== SubscriptionPlan.PREMIUM) {
        return characters.filter((c) => !c.isPremium);
      }
    }

    return characters;
  }

  async getActive(id: string, { userId }: { userId?: string } = {}) {
    const character = await this.prisma.aICharacter.findFirst({
      where: {
        id,
        isActive: true,
      },
      include: {
        sessions: false,
      },
    });

    if (!character) {
      throw notFound(
        'CHARACTER_NOT_FOUND',
        'AI character not found',
      );
    }

    // Free users must not access premium characters directly.
    if (userId && character.isPremium) {
      const plan = await this.usage.getPlan(userId);
      if (plan !== SubscriptionPlan.PREMIUM) {
        throw notFound(
          'CHARACTER_NOT_FOUND',
          'AI character not found',
        );
      }
    }

    return character;
  }

  async scenarios(): Promise<string[]> {
    return [
      'daily',
      'interview',
      'travel',
      'business',
      'technology',
      'education',
      'shopping',
      'restaurant',
      'smalltalk',
      'publicspeaking',
    ];
  }
}