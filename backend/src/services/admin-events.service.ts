import { EventEmitter } from "events";

export type AdminDomainEventType =
  | "USER_REGISTERED"
  | "USER_LOGIN"
  | "USER_LOGOUT"
  | "PRESENCE_CHANGED"
  | "DOCUMENT_CHANGED"
  | "AI_USAGE_CHANGED"
  | "PAYMENT_CHANGED"
  | "SUBSCRIPTION_CHANGED"
  | "SUPPORT_TICKET_CHANGED"
  | "ADMIN_ACTIVITY";

export interface AdminDomainEvent {
  type: AdminDomainEventType;
  timestamp: string;
}

/**
 * Pluggable transport interface so horizontal multi-instance deployments
 * can attach a shared Redis Pub/Sub or PostgreSQL LISTEN/NOTIFY adapter
 * without modifying callers.
 */
export interface AdminEventBrokerAdapter {
  readonly mode: string;
  publish(event: AdminDomainEvent): void | Promise<void>;
}

export interface AdminEventBusDiagnostics {
  transport: "process-local-event-emitter";
  multiInstanceSupported: false;
  activeListeners: number;
  emittedCount: number;
}

/**
 * Process-local event bus for immediate SSE snapshot pushes within a single
 * Node.js backend instance. Does NOT broadcast across horizontally scaled
 * instances; cross-instance updates rely on periodic PostgreSQL-backed SSE
 * snapshots and REST polling.
 */
class AdminEventsBus extends EventEmitter {
  private externalAdapter: AdminEventBrokerAdapter | null = null;
  private emittedCount = 0;

  public setExternalAdapter(adapter: AdminEventBrokerAdapter | null): void {
    this.externalAdapter = adapter;
  }

  public getBrokerMode(): string {
    return this.externalAdapter?.mode ?? "process-local-event-emitter+db-snapshot-poll";
  }

  public emitDomainEvent(type: AdminDomainEventType): void {
    this.emittedCount += 1;
    const event: AdminDomainEvent = {
      type,
      timestamp: new Date().toISOString(),
    };
    this.emit("domain-event", event);
    if (this.externalAdapter) {
      void Promise.resolve(this.externalAdapter.publish(event)).catch(() => {});
    }
  }

  /**
   * Entry point for external pub/sub subscribers to dispatch remote events
   * to SSE listeners attached to this instance.
   */
  public receiveExternalEvent(event: AdminDomainEvent): void {
    this.emit("domain-event", event);
  }

  public getDiagnostics(): AdminEventBusDiagnostics {
    return {
      transport: "process-local-event-emitter",
      multiInstanceSupported: false,
      activeListeners: this.listenerCount("domain-event"),
      emittedCount: this.emittedCount,
    };
  }
}

export const adminEventsBus = new AdminEventsBus();
adminEventsBus.setMaxListeners(100);
