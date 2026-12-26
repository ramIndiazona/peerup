import { AICharactersService } from './ai-characters.service';

describe('AICharactersService.list (Premium character filtering)', () => {
  const premiumChar = {
    id: 'char-premium',
    name: 'Premium Tutor',
    isPremium: true,
    isActive: true,
  };
  const freeChar = {
    id: 'char-free',
    name: 'Free Partner',
    isPremium: false,
    isActive: true,
  };

  function makeService(plan: 'PREMIUM' | 'FREE', characters: any[]) {
    const prisma = {
      aICharacter: {
        findMany: jest.fn().mockResolvedValue(characters),
      },
    };
    const usage = {
      getPlan: jest.fn().mockResolvedValue(plan),
    };
    return new AICharactersService(prisma as any, usage as any);
  }

  it('returns all characters (including premium) to a Premium user', async () => {
    const service = makeService('PREMIUM', [premiumChar, freeChar]);
    const result = await service.list({ userId: 'user-1' });

    expect(result).toHaveLength(2);
    expect(result.map((c) => c.id)).toContain('char-premium');
    expect(result.map((c) => c.id)).toContain('char-free');
  });

  it('filters out premium characters for a free user', async () => {
    const service = makeService('FREE', [premiumChar, freeChar]);
    const result = await service.list({ userId: 'user-1' });

    expect(result).toHaveLength(1);
    expect(result.map((c) => c.id)).toEqual(['char-free']);
    expect(result.map((c) => c.id)).not.toContain('char-premium');
  });

  it('does not call usage.getPlan when no userId is provided', async () => {
    const getPlan = jest.fn().mockResolvedValue('FREE');
    const prisma = {
      aICharacter: {
        findMany: jest.fn().mockResolvedValue([premiumChar]),
      },
    };
    const usage = { getPlan };
    const service = new AICharactersService(prisma as any, usage as any);

    await service.list();

    expect(getPlan).not.toHaveBeenCalled();
  });
});

describe('AICharactersService.getActive (Premium character access)', () => {
  const premiumChar = {
    id: 'char-premium',
    name: 'Premium Tutor',
    isPremium: true,
    isActive: true,
  };

  it('denies a free user access to a premium character', async () => {
    const prisma = {
      aICharacter: {
        findFirst: jest.fn().mockResolvedValue(premiumChar),
      },
    };
    const usage = {
      getPlan: jest.fn().mockResolvedValue('FREE'),
    };
    const service = new AICharactersService(prisma as any, usage as any);

    await expect(
      service.getActive('char-premium', { userId: 'user-1' }),
    ).rejects.toMatchObject({
      code: 'CHARACTER_NOT_FOUND',
      statusCode: 404,
    });
  });

  it('allows a Premium user to access a premium character', async () => {
    const prisma = {
      aICharacter: {
        findFirst: jest.fn().mockResolvedValue(premiumChar),
      },
    };
    const usage = {
      getPlan: jest.fn().mockResolvedValue('PREMIUM'),
    };
    const service = new AICharactersService(prisma as any, usage as any);

    const result = await service.getActive('char-premium', { userId: 'user-1' });
    expect(result.id).toBe('char-premium');
  });
});
