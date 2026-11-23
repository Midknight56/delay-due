export type ReadComparison<Device, Cloud> =
  | { status: 'agree'; read: Device; needsPick: false }
  | { status: 'differ'; device: Device; cloud: Cloud; needsPick: true }
  | { status: 'pending'; read: Device; needsPick: false; message: string };

export function compareReads<Device extends { class: string }, Cloud extends { class: string }>(
  device: Device,
  cloud: Cloud | null | undefined,
): ReadComparison<Device, Cloud> {
  if (!cloud) {
    return { status: 'pending', read: device, needsPick: false, message: 'Second reader not run yet' };
  }
  if (device.class === cloud.class) return { status: 'agree', read: device, needsPick: false };
  return { status: 'differ', device, cloud, needsPick: true };
}
