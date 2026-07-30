import { FiAlertTriangle } from 'react-icons/fi';
import { Modal, ModalHeader, ModalFooter, Button } from './Primitives.jsx';

export function ConfirmDelete({ open, title, message, confirmLabel = 'Delete', onConfirm, onCancel, busy = false }) {
  return (
    <Modal open={open} onClose={onCancel} width={460} zIndex={80}>
      <ModalHeader icon={FiAlertTriangle} title={title || 'Are you sure?'} subtitle="This cannot be undone" />

      <div className="px-5 py-5">
        <p className="text-[14px] leading-relaxed text-[#c1c2c5]">{message}</p>
      </div>

      <ModalFooter>
        <Button onClick={onCancel} disabled={busy}>
          Cancel
        </Button>
        <Button variant="danger" onClick={onConfirm} disabled={busy}>
          {busy ? 'Working' : confirmLabel}
        </Button>
      </ModalFooter>
    </Modal>
  );
}

export default ConfirmDelete;
