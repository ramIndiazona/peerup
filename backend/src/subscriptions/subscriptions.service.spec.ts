import { SubscriptionService } from './subscriptions.service';
import { ApiException } from '../common/errors/api.exception';

describe('SubscriptionService.assertPremium (centralized Premium authorization)', () => {
  const future30 = new Date(Date.now() + 86_400_000 * 30);
  const past1 = new Date(Date.now() - 86_400_000);

  function makeService(subRow: any) {
    const prisma = {
      subscription: {
        findUnique: jest.fn().mockResolvedValue(subRow),
      },
    };
    return new SubscriptionService(prisma as any, undefined as any);
  }

  it('throws 403 PREMIUM_REQUIRED for a free user', async () => {
    const service = makeService({
      plan: 'FREE',
      status: 'INACTIVE',
      renewsAt: null,
    });
    await expect(service.assertPremium('user-1')).rejects.toMatchObject({
      code: 'PREMIUM_REQUIRED',
      statusCode: 403,
      message: expect.stringContaining('Premium subscription'),
    });
  });

  it('passes for an active Premium user', async () => {
    const service = makeService({
      plan: 'PREMIUM',
      status: 'ACTIVE',
      renewsAt: future30,
    });
    await expect(service.assertPremium('user-1')).resolves.toBeUndefined();
  });

  it('throws 403 PREMIUM_REQUIRED for an expired Premium user', async () => {
    const service = makeService({
      plan: 'PREMIUM',
      status: 'ACTIVE',
      renewsAt: past1,
    });
    await expect(service.assertPremium('user-1')).rejects.toMatchObject({
      code: 'PREMIUM_REQUIRED',
      statusCode: 403,
    });
  });

  it('throws 403 PREMIUM_REQUIRED when no subscription exists', async () => {
    const service = makeService(null);
    await expect(service.assertPremium('user-1')).rejects.toMatchObject({
      code: 'PREMIUM_REQUIRED',
      statusCode: 403,
    });
  });

  it('throws 403 when subscription is canceled', async () => {
    const service = makeService({
      plan: 'PREMIUM',
      status: 'CANCELED',
      renewsAt: future30,
    });
    await expect(service.assertPremium('user-1')).rejects.toMatchObject({
      code: 'PREMIUM_REQUIRED',
      statusCode: 403,
    });
  });

  it('queries Prisma by userId and never trusts client-supplied plan', async () => {
    const findUnique = jest.fn().mockResolvedValue({
      plan: 'PREMIUM',
      status: 'ACTIVE',
      renewsAt: future30,
    });
    const prisma = { subscription: { findUnique } };
    const service = new SubscriptionService(prisma as any, undefined as any);

    await service.assertPremium('user-42');

    expect(findUnique).toHaveBeenCalledWith({ where: { userId: 'user-42' } });
  });
});
