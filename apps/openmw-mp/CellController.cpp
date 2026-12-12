#include "CellController.hpp"

#include <iostream>
#include "Cell.hpp"
#include "Player.hpp"
#include "Script/Script.hpp"

CellController::CellController()
{

}

CellController::~CellController()
{
}

CellController *CellController::sThis = nullptr;

void CellController::create()
{
    assert(!sThis);
    sThis = new CellController;
}

void CellController::destroy()
{
    assert(sThis);
    delete sThis;
    sThis = nullptr;
}

CellController *CellController::get()
{
    assert(sThis);
    return sThis;
}

Cell *CellController::getCell(const ESM::Cell *esmCell)
{
    if (esmCell->isExterior())
        return getCellByXY(esmCell->mData.mX, esmCell->mData.mY);
    else
        return getCellByName(esmCell->mName);
}


Cell *CellController::getCellByXY(int x, int y)
{
    ESM::Cell exterior;
    exterior.mData.mFlags = 0;
    exterior.mData.mX = x;
    exterior.mData.mY = y;
    Cell* found = getCellByDescription(exterior.getShortDescription());
    if (found == nullptr)
        LOG_APPEND(TimedLog::LOG_INFO, "- Attempt to get Cell at %i, %i failed!", x, y);
    return found;
}

Cell *CellController::getCellByName(std::string cellName)
{
    Cell* found = getCellByDescription(cellName);
    if (found == nullptr)
        LOG_APPEND(TimedLog::LOG_INFO, "- Attempt to get Cell at %s failed!", cellName.c_str());
    return found;
}

Cell *CellController::getCellByDescription(std::string_view description)
{
    const auto found = cellsByDescription.find(std::string(description));
    return found == cellsByDescription.end() ? nullptr : found->second;
}

Cell *CellController::addCell(ESM::Cell cellData)
{
    LOG_APPEND(TimedLog::LOG_INFO, "- Loaded cells: %d", cells.size());
    const std::string description = cellData.getShortDescription();
    if (const auto found = cellsByDescription.find(description); found != cellsByDescription.end())
    {
        LOG_APPEND(TimedLog::LOG_INFO, "- Found %s in CellController", description.c_str());
        return found->second;
    }

    LOG_APPEND(TimedLog::LOG_INFO, "- Adding %s to CellController", description.c_str());
    auto ownedCell = std::make_unique<Cell>(cellData);
    Cell *cell = ownedCell.get();
    cells.push_back(std::move(ownedCell));
    cellsByDescription.emplace(description, cell);
    return cell;
}

void CellController::removeCell(Cell *cell)
{
    if (cell == nullptr)
        return;

    const std::string description = cell->getShortDescription();
    for (auto it = cells.begin(); it != cells.end();)
    {
        if (*it != nullptr && it->get() == cell)
        {
            Script::Call<Script::CallbackIdentity("OnCellDeletion")>(description.c_str());
            LOG_APPEND(TimedLog::LOG_INFO, "- Removing %s from CellController", description.c_str());
            cellsByDescription.erase(description);
            it = cells.erase(it);
        }
        else
            ++it;
    }
}

void CellController::deletePlayer(Player *player)
{
    LOG_APPEND(TimedLog::LOG_INFO, "- Iterating through Cells from Player %s", player->npc.mName.c_str());

    std::vector<Cell*> toDelete;

    auto it = player->getCells()->begin();
    const auto endIter = player->getCells()->end();

    for (; it != endIter; ++it)
    {
        Cell *c = *it;
        c->removePlayer(player, false);
        if (c->players.empty())
            toDelete.push_back(c);
    }

    for (auto &&cell : toDelete)
    {
        LOG_APPEND(TimedLog::LOG_INFO, "- Cell %s has no players left", cell->getShortDescription().c_str());
        removeCell(cell);
    }
}

void CellController::update(Player *player)
{
    constexpr std::size_t sMaximumLoadedCellsPerPlayer = 36;
    constexpr int sMaximumExteriorRadius = 6;
    std::vector<Cell*> toDelete;

    // Process UNLOAD transitions first so legitimate cell transitions free slots before LOAD.
    for (const bool processLoads : { false, true })
    {
        for (auto &&cell : player->cellStateChanges)
        {
            const bool isLoad = cell.type == mwmp::CellState::LOAD;
            if (isLoad != processLoads)
                continue;

            if (isLoad)
            {
                if (player->getCells()->size() >= sMaximumLoadedCellsPerPlayer)
                    continue;
                if (!cell.cell.isExterior())
                {
                    if (cell.cell.mName.empty() || cell.cell.mName.size() > 256)
                        continue;
                }
                else if (player->cell.isExterior())
                {
                    const long long dx = static_cast<long long>(cell.cell.getGridX())
                        - static_cast<long long>(player->cell.getGridX());
                    const long long dy = static_cast<long long>(cell.cell.getGridY())
                        - static_cast<long long>(player->cell.getGridY());
                    if (std::abs(dx) > sMaximumExteriorRadius || std::abs(dy) > sMaximumExteriorRadius)
                        continue;
                }
                Cell *c = addCell(cell.cell);
                c->addPlayer(player);
            }
            else
            {
                Cell *c = !cell.cell.isExterior()
                    ? getCellByName(cell.cell.mName)
                    : getCellByXY(cell.cell.getGridX(), cell.cell.getGridY());

                if (c != nullptr)
                {
                    c->removePlayer(player);
                    if (c->players.empty()
                        && std::find(toDelete.begin(), toDelete.end(), c) == toDelete.end())
                    {
                        toDelete.push_back(c);
                    }
                }
            }
        }
    }
    for (auto &&cell : toDelete)
    {
        if (cell->players.empty())
        {
            LOG_APPEND(TimedLog::LOG_INFO, "- Cell %s has no players left", cell->getShortDescription().c_str());
            removeCell(cell);
        }
    }
}
