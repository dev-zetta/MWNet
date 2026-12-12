#include "ApplicationPacketReceiver.hpp"

#include <utility>

namespace mwmp::transport
{
    ApplicationPacketReceiver::ApplicationPacketReceiver(ApplicationPacketFlow flow,
        std::size_t maximumSnapshotSubjects)
        : mFlow(flow)
        , mSequences(maximumSnapshotSubjects,
              flow == ApplicationPacketFlow::ClientToServer && maximumSnapshotSubjects >= 256
                  ? std::min<std::size_t>(256, maximumSnapshotSubjects / 2)
                  : 0)
    {
    }

    ApplicationReceiveResult ApplicationPacketReceiver::receive(
        const TransportMessage& message, ReceivedApplicationPacket& packet)
    {
        ApplicationPacket decoded;
        const protocol::DecodeResult decode = decodeApplicationPacket(message, mFlow, decoded);
        if (!decode)
            return { ApplicationReceiveStatus::Invalid, decode };

        const std::uint64_t effectiveSubject
            = mFlow == ApplicationPacketFlow::ClientToServer
                && (message.lane == MessageLane::System || message.lane == MessageLane::Player)
            ? message.connection.value : decoded.subject;

        if (message.delivery == DeliveryMode::Unreliable
            && !mSequences.accept(message.connection, message.lane,
                effectiveSubject, decoded.sequence))
        {
            return { ApplicationReceiveStatus::StaleSnapshot, decode };
        }

        ReceivedApplicationPacket accepted;
        accepted.sender = message.connection;
        accepted.id = decoded.id;
        accepted.subject = effectiveSubject;
        accepted.sequence = decoded.sequence;
        accepted.payload = std::move(decoded.payload);
        packet = std::move(accepted);
        return { ApplicationReceiveStatus::Accepted, decode };
    }

    void ApplicationPacketReceiver::removeConnection(TransportConnectionId connection)
    {
        mSequences.erase(connection);
    }

    void ApplicationPacketReceiver::clear()
    {
        mSequences.clear();
    }
}
