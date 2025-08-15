import { describe, it, expect, beforeEach } from "vitest";

interface Pool {
  creator: string;
  description: string;
  stxBalance: bigint;
  active: boolean;
}

interface MockContract {
  admin: string;
  paused: boolean;
  nextPoolId: bigint;
  pools: Map<bigint, Pool>;
  poolTokenBalances: Map<string, bigint>; // JSON.stringify({poolId, token})
  donorContributions: Map<string, bigint>; // JSON.stringify({poolId, donor, token?})
  MAX_METADATA_LEN: number;

  isAdmin(caller: string): boolean;
  setPaused(caller: string, pause: boolean): { value: boolean } | { error: number };
  createPool(caller: string, description: string): { value: bigint } | { error: number };
  deactivatePool(caller: string, poolId: bigint): { value: boolean } | { error: number };
  donateStx(caller: string, poolId: bigint, amount: bigint): { value: boolean } | { error: number };
  donateToken(caller: string, poolId: bigint, amount: bigint, token: string): { value: boolean } | { error: number };
  getPoolInfo(poolId: bigint): { value: Pool } | { error: number };
  getPoolStxBalance(poolId: bigint): { value: bigint } | { error: number };
  getPoolTokenBalance(poolId: bigint, token: string): { value: bigint };
  getDonorContribution(poolId: bigint, donor: string, token: string | null): { value: bigint };
}

const mockContract: MockContract = {
  admin: "ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM",
  paused: false,
  nextPoolId: 1n,
  pools: new Map<bigint, Pool>(),
  poolTokenBalances: new Map<string, bigint>(),
  donorContributions: new Map<string, bigint>(),
  MAX_METADATA_LEN: 512,

  isAdmin(caller: string) {
    return caller === this.admin;
  },

  setPaused(caller: string, pause: boolean) {
    if (!this.isAdmin(caller)) return { error: 100 };
    this.paused = pause;
    return { value: pause };
  },

  createPool(caller: string, description: string) {
    if (this.paused) return { error: 103 };
    if (description.length > this.MAX_METADATA_LEN) return { error: 106 };
    const poolId = this.nextPoolId;
    if (this.pools.has(poolId)) return { error: 107 };
    this.pools.set(poolId, {
      creator: caller,
      description,
      stxBalance: 0n,
      active: true,
    });
    this.nextPoolId += 1n;
    return { value: poolId };
  },

  deactivatePool(caller: string, poolId: bigint) {
    if (!this.isAdmin(caller)) return { error: 100 };
    const pool = this.pools.get(poolId);
    if (!pool) return { error: 102 };
    pool.active = false;
    return { value: true };
  },

  donateStx(caller: string, poolId: bigint, amount: bigint) {
    if (this.paused) return { error: 103 };
    if (amount <= 0n) return { error: 101 };
    const pool = this.pools.get(poolId);
    if (!pool || !pool.active) return { error: 102 };
    pool.stxBalance += amount;
    const key = JSON.stringify({ poolId, donor: caller, token: null });
    this.donorContributions.set(key, (this.donorContributions.get(key) || 0n) + amount);
    return { value: true };
  },

  donateToken(caller: string, poolId: bigint, amount: bigint, token: string) {
    if (this.paused) return { error: 103 };
    if (amount <= 0n) return { error: 101 };
    const pool = this.pools.get(poolId);
    if (!pool || !pool.active) return { error: 102 };
    const key = JSON.stringify({ poolId, token });
    this.poolTokenBalances.set(key, (this.poolTokenBalances.get(key) || 0n) + amount);
    const contribKey = JSON.stringify({ poolId, donor: caller, token });
    this.donorContributions.set(contribKey, (this.donorContributions.get(contribKey) || 0n) + amount);
    return { value: true };
  },

  getPoolInfo(poolId: bigint) {
    const pool = this.pools.get(poolId);
    if (!pool) return { error: 102 };
    return { value: { ...pool } };
  },

  getPoolStxBalance(poolId: bigint) {
    const pool = this.pools.get(poolId);
    if (!pool) return { error: 102 };
    return { value: pool.stxBalance };
  },

  getPoolTokenBalance(poolId: bigint, token: string) {
    const key = JSON.stringify({ poolId, token });
    return { value: this.poolTokenBalances.get(key) || 0n };
  },

  getDonorContribution(poolId: bigint, donor: string, token: string | null) {
    const key = JSON.stringify({ poolId, donor, token });
    return { value: this.donorContributions.get(key) || 0n };
  },
};

describe("ImpactTrace Donation Pool Contract", () => {
  beforeEach(() => {
    mockContract.admin = "ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM";
    mockContract.paused = false;
    mockContract.nextPoolId = 1n;
    mockContract.pools = new Map();
    mockContract.poolTokenBalances = new Map();
    mockContract.donorContributions = new Map();
  });

  it("should create a new pool", () => {
    const result = mockContract.createPool("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", "Help the environment");
    expect(result).toEqual({ value: 1n });
    const poolInfo = mockContract.getPoolInfo(1n);
    expect(poolInfo).toEqual({
      value: {
        creator: "ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY",
        description: "Help the environment",
        stxBalance: 0n,
        active: true,
      },
    });
  });

  it("should prevent creating pool with long metadata", () => {
    const longDesc = "a".repeat(513);
    const result = mockContract.createPool("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", longDesc);
    expect(result).toEqual({ error: 106 });
  });

  it("should donate STX to a pool", () => {
    mockContract.createPool("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", "Cause");
    const result = mockContract.donateStx("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", 1n, 1000n);
    expect(result).toEqual({ value: true });
    expect(mockContract.getPoolStxBalance(1n)).toEqual({ value: 1000n });
    expect(mockContract.getDonorContribution(1n, "ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", null)).toEqual({ value: 1000n });
  });

  it("should donate token to a pool", () => {
    mockContract.createPool("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", "Cause");
    const result = mockContract.donateToken("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", 1n, 500n, "TOKEN_CONTRACT");
    expect(result).toEqual({ value: true });
    expect(mockContract.getPoolTokenBalance(1n, "TOKEN_CONTRACT")).toEqual({ value: 500n });
    expect(mockContract.getDonorContribution(1n, "ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", "TOKEN_CONTRACT")).toEqual({ value: 500n });
  });

  it("should deactivate a pool by admin", () => {
    mockContract.createPool("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", "Cause");
    const result = mockContract.deactivatePool(mockContract.admin, 1n);
    expect(result).toEqual({ value: true });
    const poolInfo = mockContract.getPoolInfo(1n);
    if ("value" in poolInfo) {
      expect(poolInfo.value.active).toBe(false);
    }
  });

  it("should not allow donations when paused", () => {
    mockContract.setPaused(mockContract.admin, true);
    mockContract.createPool("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", "Cause");
    const result = mockContract.donateStx("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", 1n, 100n);
    expect(result).toEqual({ error: 103 });
  });

  it("should prevent donation to inactive pool", () => {
    mockContract.createPool("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", "Cause");
    mockContract.deactivatePool(mockContract.admin, 1n);
    const result = mockContract.donateStx("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", 1n, 100n);
    expect(result).toEqual({ error: 102 });
  });

  it("should prevent zero amount donation", () => {
    mockContract.createPool("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", "Cause");
    const result = mockContract.donateStx("ST2CY5V39NHDP5PWEYNE3GT6RMOZYXLD0WR2A56JY", 1n, 0n);
    expect(result).toEqual({ error: 101 });
  });
});