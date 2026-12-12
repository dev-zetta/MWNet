#ifndef OPENMW_PROCESSOROBJECTANIMPLAY_HPP
#define OPENMW_PROCESSOROBJECTANIMPLAY_HPP

#include "../ObjectProcessor.hpp"
#include "apps/openmw-mp/CellController.hpp"

namespace mwmp
{
    class ProcessorObjectAnimPlay : public ObjectProcessor
    {
    public:
        ProcessorObjectAnimPlay()
        {
            BPP_INIT(ID_OBJECT_ANIM_PLAY)
        }

        void Do(ObjectPacket &packet, Player &player, BaseObjectList &objectList) override
        {
            Cell* serverCell = CellController::get()->getCell(&objectList.cell);
            if (serverCell == nullptr)
                return;
            const auto& playersInCell = serverCell->getPlayers();
            if (std::find(playersInCell.begin(), playersInCell.end(), &player) == playersInCell.end())
                return;
            serverCell->sendToLoaded(&packet, &objectList);
        }
    };
}

#endif //OPENMW_PROCESSOROBJECTANIMPLAY_HPP
